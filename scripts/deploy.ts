import { ethers } from "hardhat";

const SQRT_PRICE_1_1 = "79228162514264337593543950336"; // 2^96

async function main() {
  const [deployer, owner1, owner2, owner3, platform] = await ethers.getSigners();
  console.log("Deployer:", deployer.address);

  // 1) Mock USDC/USDT
  const Mock = await ethers.getContractFactory("MockERC20");
  const usdc = await Mock.deploy("USD Coin", "USDC", 6);
  await usdc.waitForDeployment();
  const usdt = await Mock.deploy("Tether USD", "USDT", 6);
  await usdt.waitForDeployment();
  console.log("USDC:", await usdc.getAddress());
  console.log("USDT:", await usdt.getAddress());

  await (await usdc.mint(deployer.address, 1_000_000n * 1_000_000n)).wait();

  // 2) v4 PoolManager
  const PM = await ethers.getContractFactory("PoolManager");
  const poolManager = await PM.deploy();
  await poolManager.waitForDeployment();
  console.log("PoolManager:", await poolManager.getAddress());

  // 3) CREATE2 helper
  const Deployer = await ethers.getContractFactory("HookDeployer");
  const hookDeployer = await Deployer.deploy();
  await hookDeployer.waitForDeployment();

  // 4) Mine & deploy AirbnbHook with correct address bits
  const Hook = await ethers.getContractFactory("AirbnbHook");
  const init = Hook.getDeployTransaction(await poolManager.getAddress()).data!;
  const initHash = ethers.keccak256(init);
  let salt = 0n;
  let hookAddr = "";
  for (;;) {
    try {
      const tx = await hookDeployer.deploy(salt, init);
      const rc = await tx.wait();
      const ev = rc?.logs?.find((l: any) => l.fragment?.name === "Deployed");
      hookAddr = ev?.args?.addr ?? (await hookDeployer.compute(salt, initHash));
      console.log("Hook deployed at", hookAddr, "with salt", salt.toString());
      break;
    } catch {
      salt += 1n;
      if (salt % 100n === 0n) process.stdout.write(".");
    }
  }
  const hook = Hook.attach(hookAddr);

  // 5) BookingManager
  const BM = await ethers.getContractFactory("BookingManager");
  const mgr = await BM.deploy(
    platform.address,
    await usdc.getAddress(),
    await usdt.getAddress(),
    await poolManager.getAddress(),
    hookAddr
  );
  await mgr.waitForDeployment();
  console.log("BookingManager:", await mgr.getAddress());

  // 6) Initialize pool at ~1:1
  await (await mgr.initializePool(SQRT_PRICE_1_1)).wait();

  // 7) Seed 3 apartments
  await (await mgr.setApartment(1, owner1.address, 1000n * 1_000_000n)).wait();
  await (await mgr.setApartment(2, owner2.address, 1500n * 1_000_000n)).wait();
  await (await mgr.setApartment(3, owner3.address, 2000n * 1_000_000n)).wait();

  // 8) Approve + Book apt #1
  await (await usdc.approve(await mgr.getAddress(), 2_000n * 1_000_000n)).wait();
  await (await mgr.deposit(1)).wait();
  console.log("Booked apt #1 (liquidity added; hook events fired)");

  // 9) Withdraw as host (owner1)
  const mgrOwner1 = mgr.connect(owner1);
  await (await mgrOwner1.withdraw(1)).wait();

  const balOwner1 = await usdc.balanceOf(owner1.address);
  const balPlatform = await usdc.balanceOf(platform.address);
  console.log("Owner1 USDC:", balOwner1.toString());
  console.log("Platform USDC:", balPlatform.toString());
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
