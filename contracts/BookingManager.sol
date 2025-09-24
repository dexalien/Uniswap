// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IPoolManager} from "v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "v4-core/src/types/Currency.sol";
import {PoolInitializer} from "v4-periphery/src/libraries/PoolInitializer.sol";
import {CurrencySettler} from "v4-periphery/src/libraries/CurrencySettler.sol";

import {AirbnbHook} from "./hooks/AirbnbHook.sol";

/// @notice Single-payment controller:
/// - deposit(): pull USDC, lock & add liquidity with hookData
/// - withdraw(): lock & remove liquidity, then split 97% principal to owner, 3%+yield to platform
contract BookingManager {
    using CurrencyLibrary for Currency;
    using CurrencySettler for Currency;

    address public immutable platform;
    IERC20  public immutable usdc;
    IERC20  public immutable second;
    IPoolManager public immutable poolManager;
    AirbnbHook public immutable hook;

    struct Apartment { address owner; uint256 priceUSDC; }
    mapping(uint256 => Apartment) public apartments;
    mapping(uint256 => int256)   public aptLiquidity;

    PoolKey public poolKey;
    bool public poolInitialized;

    event Booked(uint256 indexed aptId, address indexed payer, uint256 price);
    event Withdrawn(uint256 indexed aptId, uint256 ownerPayout, uint256 platformPayout, uint256 out0, uint256 out1);

    constructor(address _platform, address _usdc, address _second, address _poolManager, address _hook) {
        platform = _platform;
        usdc = IERC20(_usdc);
        second = IERC20(_second);
        poolManager = IPoolManager(_poolManager);
        hook = AirbnbHook(_hook);

        (Currency c0, Currency c1) = _usdc < _second
            ? (Currency.wrap(_usdc), Currency.wrap(_second))
            : (Currency.wrap(_second), Currency.wrap(_usdc));

        poolKey = PoolKey({
            currency0: c0,
            currency1: c1,
            hooks: IHooks(address(hook)),
            fee: 3000,        // 0.3% tier
            tickSpacing: 60   // example spacing
        });
    }

    // Admin: set the 3 demo apartments
    function setApartment(uint256 aptId, address owner, uint256 priceUSDC) external {
        apartments[aptId] = Apartment(owner, priceUSDC);
    }

    // Initialize pool at ~1:1 (sqrtPriceX96 = 2^96)
    function initializePool(uint160 sqrtPriceX96) external {
        require(!poolInitialized, "already");
        PoolInitializer.initialize(poolManager, poolKey, sqrtPriceX96);
        poolInitialized = true;
    }

    // Guest books & pays
    function deposit(uint256 aptId) external {
        Apartment memory apt = apartments[aptId];
        require(apt.owner != address(0), "invalid apt");
        require(poolInitialized, "pool not initialized");

        uint256 amountUSDC = apt.priceUSDC;
        require(usdc.transferFrom(msg.sender, address(this), amountUSDC), "transferFrom");
        usdc.approve(address(poolManager), amountUSDC);
        second.approve(address(poolManager), type(uint256).max);

        bytes memory hookData = abi.encode(aptId, msg.sender, amountUSDC);

        poolManager.lock(abi.encode(AddLiqParams({
            key: poolKey,
            hookData: hookData,
            usdcIn: amountUSDC
        })));

        aptLiquidity[aptId] += int256(amountUSDC);
        emit Booked(aptId, msg.sender, amountUSDC);
    }

    // Host withdraws
    function withdraw(uint256 aptId) external {
        Apartment memory apt = apartments[aptId];
        require(msg.sender == apt.owner, "only owner");
        int256 liq = aptLiquidity[aptId];
        require(liq > 0, "nothing to withdraw");

        bytes memory hookData = abi.encode(aptId);
        poolManager.lock(abi.encode(RemoveLiqParams({
            key: poolKey,
            hookData: hookData,
            liqToRemove: -liq
        })));

        // take owed amounts from PM vault
        Currency c0 = poolKey.currency0;
        Currency c1 = poolKey.currency1;
        uint256 out0 = c0.take(poolManager, address(this));
        uint256 out1 = c1.take(poolManager, address(this));

        uint256 grossUSDC = (Currency.unwrap(c0) == address(usdc)) ? out0 : out1;
        require(grossUSDC >= apt.priceUSDC, "gross < principal");

        uint256 ownerShare = (apt.priceUSDC * 97) / 100;
        uint256 platformShare = grossUSDC - ownerShare;

        require(usdc.transfer(apt.owner, ownerShare), "owner xfer");
        require(usdc.transfer(platform, platformShare), "platform xfer");

        aptLiquidity[aptId] = 0;
        emit Withdrawn(aptId, ownerShare, platformShare, out0, out1);
    }

    // ======== lock callback handling ========
    struct AddLiqParams { PoolKey key; bytes hookData; uint256 usdcIn; }
    struct RemoveLiqParams { PoolKey key; bytes hookData; int256 liqToRemove; }

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        require(msg.sender == address(poolManager), "only PM");

        // Try Add
        {
            (bool ok, AddLiqParams memory p) = _tryDecodeAdd(data);
            if (ok) {
                Currency c0 = p.key.currency0;
                Currency c1 = p.key.currency1;

                if (Currency.unwrap(c0) == address(usdc)) {
                    c0.settle(poolManager, address(this), p.usdcIn);
                } else {
                    c1.settle(poolManager, address(this), p.usdcIn);
                }

                IPoolManager.ModifyLiquidityParams memory mlp = IPoolManager.ModifyLiquidityParams({
                    key: p.key,
                    liquidityDelta: int256(p.usdcIn),
                    hookData: p.hookData
                });
                poolManager.modifyLiquidity(mlp);
                return bytes("");
            }
        }

        // Else Remove
        RemoveLiqParams memory r = abi.decode(data, (RemoveLiqParams));
        IPoolManager.ModifyLiquidityParams memory rm = IPoolManager.ModifyLiquidityParams({
            key: r.key,
            liquidityDelta: r.liqToRemove,
            hookData: r.hookData
        });
        poolManager.modifyLiquidity(rm);
        return bytes("");
    }

    function _tryDecodeAdd(bytes calldata data) internal pure returns (bool, AddLiqParams memory) {
        // one struct per lock in this MVP, decode directly
        AddLiqParams memory p = abi.decode(data, (AddLiqParams));
        return (true, p);
    }
}
