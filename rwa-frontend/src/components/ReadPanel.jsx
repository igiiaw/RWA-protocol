import { useAccount, useReadContracts } from "wagmi";
import { formatUnits } from "viem";
import { addressesFor } from "../config/contracts";
import { ERC20_ABI, GOV_TOKEN_ABI, VAULT_ABI } from "../config/abis";

export function ReadPanel() {
  const { address, isConnected, chainId } = useAccount();
  const ADDRESSES = addressesFor(chainId);

  const { data, isLoading } = useReadContracts({
    contracts: [
      { address: ADDRESSES.rwaToken, abi: ERC20_ABI, functionName: "balanceOf", args: [address] },
      { address: ADDRESSES.rwaToken, abi: ERC20_ABI, functionName: "symbol" },
      { address: ADDRESSES.governanceToken, abi: GOV_TOKEN_ABI, functionName: "getVotes", args: [address] },
      { address: ADDRESSES.governanceToken, abi: GOV_TOKEN_ABI, functionName: "balanceOf", args: [address] },
      { address: ADDRESSES.rwaVault, abi: VAULT_ABI, functionName: "balanceOf", args: [address] },
      { address: ADDRESSES.rwaVault, abi: VAULT_ABI, functionName: "decimals" },
    ],
    query: { enabled: isConnected && !!address, refetchInterval: 5000 },
  });

  if (!isConnected) {
    return <Card title="Your Position"><p style={muted}>Connect your wallet to view balances.</p></Card>;
  }
  if (isLoading || !data) {
    return <Card title="Your Position"><p style={muted}>Loading…</p></Card>;
  }

  const rwaBal   = data[0]?.result ?? 0n;
  const rwaSym   = data[1]?.result ?? "RWA";
  const votes    = data[2]?.result ?? 0n;
  const govBal   = data[3]?.result ?? 0n;
  const vShares  = data[4]?.result ?? 0n;
  const vDec     = data[5]?.result ?? 24;

  return (
    <Card title="Your Position">
      <Row label={`${rwaSym} balance`}        value={`${fmt(rwaBal, 18)} ${rwaSym}`} />
      <Row label="Governance token balance"   value={`${fmt(govBal, 18)} gRWA`} />
      <Row label="Voting power"               value={`${fmt(votes, 18)} votes`} />
      <Row label="Vault shares"               value={`${fmt(vShares, vDec)} v${rwaSym}`} />
      {govBal > 0n && votes === 0n && (
        <p style={{ ...muted, marginTop: 10, color: "#b45309" }}>
          You hold governance tokens but have 0 voting power. Delegate to yourself
          (in the Governance section) to activate it.
        </p>
      )}
    </Card>
  );
}

function fmt(v, dec) {
  const n = Number(formatUnits(v, dec));
  return n.toLocaleString(undefined, { maximumFractionDigits: 4 });
}

export function Card({ title, children }) {
  return (
    <div style={card}>
      <h3 style={cardTitle}>{title}</h3>
      {children}
    </div>
  );
}

function Row({ label, value }) {
  return (
    <div style={{ display: "flex", justifyContent: "space-between", padding: "6px 0" }}>
      <span style={{ color: "#6b7280" }}>{label}</span>
      <span style={{ fontFamily: "monospace" }}>{value}</span>
    </div>
  );
}

const card = { border: "1px solid #e5e7eb", borderRadius: 12, padding: 20, marginBottom: 20 };
const cardTitle = { margin: "0 0 12px", fontSize: 16 };
const muted = { color: "#9ca3af", fontSize: 14 };
