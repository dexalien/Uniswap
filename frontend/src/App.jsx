import React, { useEffect, useMemo, useState } from "react";
import { ethers } from "ethers";

// === SimpleBooking ABI (must match the Remix contract) ===
const ABI = [
  { inputs:[{internalType:"address",name:"_platform",type:"address"}], stateMutability:"nonpayable", type:"constructor" },
  { inputs:[{internalType:"uint256",name:"aptId",type:"uint256"}], name:"book", outputs:[], stateMutability:"payable", type:"function" },
  { inputs:[{internalType:"uint256",name:"aptId",type:"uint256"}], name:"withdraw", outputs:[], stateMutability:"nonpayable", type:"function" },
  { inputs:[{internalType:"uint256",name:"aptId",type:"uint256"},{internalType:"address",name:"owner",type:"address"},{internalType:"uint256",name:"priceWei",type:"uint256"}], name:"setApartment", outputs:[], stateMutability:"nonpayable", type:"function" },
  { inputs:[{internalType:"uint256",name:"aptId",type:"uint256"}], name:"getApartment", outputs:[
    {internalType:"address",name:"owner",type:"address"},
    {internalType:"uint256",name:"priceWei",type:"uint256"},
    {internalType:"bool",name:"booked",type:"bool"},
    {internalType:"address",name:"guest",type:"address"}
  ], stateMutability:"view", type:"function" },
  { inputs:[], name:"platform", outputs:[{internalType:"address",name:"",type:"address"}], stateMutability:"view", type:"function" },
  { inputs:[{internalType:"uint256",name:"",type:"uint256"}], name:"apartments", outputs:[
    {internalType:"address",name:"owner",type:"address"},
    {internalType:"uint256",name:"priceWei",type:"uint256"},
    {internalType:"bool",name:"booked",type:"bool"},
    {internalType:"address",name:"guest",type:"address"}
  ], stateMutability:"view", type:"function" }
];

const styles = {
  wrap: { fontFamily: "system-ui, sans-serif", maxWidth: 980, margin: "24px auto", padding: "0 16px" },
  grid: { display: "grid", gap: 16, gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))" },
  card: { border: "1px solid #e5e7eb", borderRadius: 12, padding: 16 },
  row: { display: "flex", gap: 8, alignItems: "center", flexWrap: "wrap" },
  btn: { padding: "8px 12px", borderRadius: 10, border: "1px solid #111", background: "#fff", cursor: "pointer" },
  input: { padding: 8, border: "1px solid #ddd", borderRadius: 8, width: 420, maxWidth: "100%" },
  muted: { opacity: 0.7 }
};

export default function App() {
  const [addr, setAddr] = useState("");
  const [contractAddr, setContractAddr] = useState(""); // paste your Remix address here or use the input
  const [network, setNetwork] = useState("");
  const [loading, setLoading] = useState(false);
  const [apts, setApts] = useState({
    1: { owner: "", priceWei: 0n, booked: false, guest: "" },
    2: { owner: "", priceWei: 0n, booked: false, guest: "" },
    3: { owner: "", priceWei: 0n, booked: false, guest: "" },
  });

  const hasMM = typeof window !== "undefined" && window.ethereum;

  // provider/signer/contract
  const provider = useMemo(() => hasMM ? new ethers.BrowserProvider(window.ethereum) : null, [hasMM]);
  const [signer, setSigner] = useState(null);
  const contract = useMemo(() => {
    if (!signer || !contractAddr) return null;
    try { return new ethers.Contract(contractAddr, ABI, signer); } catch { return null; }
  }, [signer, contractAddr]);

  async function connect() {
    if (!hasMM) return alert("Install MetaMask");
    await window.ethereum.request({ method: "eth_requestAccounts" });
    const s = await provider.getSigner();
    setSigner(s);
    setAddr(await s.getAddress());
    const net = await provider.getNetwork();
    setNetwork(`${net.name || "network"} (${net.chainId})`);
  }

  async function refreshApt(aptId) {
    if (!contract) return;
    const [owner, priceWei, booked, guest] = await contract.getApartment(aptId);
    setApts((prev) => ({ ...prev, [aptId]: { owner, priceWei, booked, guest } }));
  }

  async function refreshAll() {
    if (!contract) return;
    await Promise.all([1,2,3].map(refreshApt));
  }

  useEffect(() => {
    if (contract) refreshAll();
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [contract]);

  async function book(aptId) {
    try {
      if (!contract) return alert("Set contract address and connect wallet first.");
      setLoading(true);
      const priceWei = apts[aptId].priceWei;
      const tx = await contract.book(aptId, { value: priceWei });
      await tx.wait();
      await refreshApt(aptId);
      alert(`Booked apartment ${aptId}!`);
    } catch (e) {
      console.error(e);
      alert(e?.shortMessage || e?.message || "Tx failed");
    } finally {
      setLoading(false);
    }
  }

  async function withdraw(aptId) {
    try {
      if (!contract) return alert("Set contract address and connect wallet first.");
      setLoading(true);
      const tx = await contract.withdraw(aptId);
      await tx.wait();
      await refreshApt(aptId);
      alert(`Withdrawn apartment ${aptId} (97% host / 3% platform).`);
    } catch (e) {
      console.error(e);
      alert(e?.shortMessage || e?.message || "Tx failed");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div style={styles.wrap}>
      <h1>Crypto Airbnb — ultra-fast demo</h1>
      <p style={styles.muted}>
        Pay exact price in ETH to book. Host withdraws → 97% to host, 3% to platform (from the smart contract).
      </p>

      <div style={{...styles.row, margin: "12px 0 20px"}}>
        <button style={styles.btn} onClick={connect}>{addr ? "Connected" : "Connect Wallet"}</button>
        <span style={styles.muted}>{addr || "—"}</span>
        <span style={styles.muted}>{network}</span>
      </div>

      <div style={{...styles.row, marginBottom: 18}}>
        <input
          style={styles.input}
          placeholder="Paste Remix contract address (SimpleBooking)"
          value={contractAddr}
          onChange={(e) => setContractAddr(e.target.value.trim())}
        />
        <button style={styles.btn} onClick={refreshAll} disabled={!contract}>Refresh</button>
      </div>

      <div style={styles.grid}>
        {[1,2,3].map((id) => {
          const data = apts[id];
          const priceEth = data.priceWei ? ethers.formatEther(data.priceWei) : "0.00";
          const isOwner = addr && data.owner && addr.toLowerCase() === data.owner.toLowerCase();
          return (
            <div key={id} style={styles.card}>
              <h3>Apartment {id}</h3>
              <p style={styles.muted}>Owner: {short(data.owner)}</p>
              <p style={styles.muted}>Price: {priceEth} ETH</p>
              <p style={styles.muted}>Booked: {String(data.booked)}</p>
              <div style={styles.row}>
                <button
                  style={styles.btn}
                  onClick={() => book(id)}
                  disabled={!contract || loading || data.booked}
                  title={data.booked ? "Already booked" : ""}
                >
                  Book
                </button>
                <button
                  style={styles.btn}
                  onClick={() => withdraw(id)}
                  disabled={!contract || loading || !data.booked || !isOwner}
                  title={!isOwner ? "Only host can withdraw" : (!data.booked ? "Not booked" : "")}
                >
                  Withdraw (Host)
                </button>
              </div>
            </div>
          );
        })}
      </div>

      <p style={{...styles.muted, marginTop: 16}}>
        Tip: Deploy <code>SimpleBooking.sol</code> on Remix (Injected Provider), copy its address here, then connect your wallet.
        You (deployer) are host for all 3 apts by default.
      </p>
    </div>
  );
}

function short(a) {
  if (!a) return "—";
  return a.slice(0, 6) + "…" + a.slice(-4);
}
