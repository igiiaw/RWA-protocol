import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { SUPPORTED_CHAINS, isChainConfigured } from "../config/contracts";

export function WalletBar() {
  const { address, isConnected, chainId } = useAccount();
  const { connect, connectors, isPending } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain } = useSwitchChain();

  if (!isConnected) {
    const injected = connectors[0];
    return (
      <div style={styles.bar}>
        <span style={styles.brand}>RWA Protocol</span>
        <button style={styles.btn} disabled={isPending}
          onClick={() => connect({ connector: injected })}>
          {isPending ? "Connecting…" : "Connect Wallet"}
        </button>
      </div>
    );
  }

  const known = SUPPORTED_CHAINS.some((c) => c.id === chainId);

  return (
    <div style={styles.bar}>
      <span style={styles.brand}>RWA Protocol</span>
      <div style={{ display: "flex", gap: 12, alignItems: "center" }}>
        <select
          style={styles.select}
          value={known ? chainId : ""}
          onChange={(e) => switchChain({ chainId: Number(e.target.value) })}
        >
          {!known && <option value="">Unsupported network</option>}
          {SUPPORTED_CHAINS.map((c) => (
            <option key={c.id} value={c.id}>
              {c.name}{isChainConfigured(c.id) ? "" : " (not deployed)"}
            </option>
          ))}
        </select>
        <span style={styles.addr}>
          {address.slice(0, 6)}…{address.slice(-4)}
        </span>
        <button style={styles.btnGhost} onClick={() => disconnect()}>
          Disconnect
        </button>
      </div>
    </div>
  );
}

/// Returns { ok, reason } describing whether the current chain is usable.
export function useChainStatus() {
  const { isConnected, chainId } = useAccount();
  if (!isConnected) return { ok: false, reason: "disconnected" };
  const known = SUPPORTED_CHAINS.some((c) => c.id === chainId);
  if (!known) return { ok: false, reason: "unsupported" };
  if (!isChainConfigured(chainId)) return { ok: false, reason: "not-deployed" };
  return { ok: true, reason: null };
}

const styles = {
  bar: {
    display: "flex", justifyContent: "space-between", alignItems: "center",
    padding: "14px 20px", borderBottom: "1px solid #e5e7eb", marginBottom: 24,
  },
  brand: { fontWeight: 700, fontSize: 18 },
  btn: {
    background: "#1d4ed8", color: "#fff", border: "none", padding: "8px 14px",
    borderRadius: 8, cursor: "pointer", fontSize: 14,
  },
  btnGhost: {
    background: "transparent", color: "#374151", border: "1px solid #d1d5db",
    padding: "8px 14px", borderRadius: 8, cursor: "pointer", fontSize: 14,
  },
  select: {
    padding: "8px 10px", borderRadius: 8, border: "1px solid #d1d5db",
    fontSize: 13, background: "#fff", cursor: "pointer",
  },
  addr: { fontFamily: "monospace", fontSize: 13, color: "#374151" },
};
