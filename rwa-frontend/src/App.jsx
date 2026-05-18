import { WalletBar, useChainStatus } from "./components/WalletBar";
import { ReadPanel } from "./components/ReadPanel";
import { VaultDeposit } from "./components/VaultDeposit";
import { AmmSwap } from "./components/AmmSwap";
import { GovernancePanel } from "./components/GovernancePanel";
import { SubgraphPanel } from "./components/SubgraphPanel";

export default function App() {
  const status = useChainStatus();

  return (
    <div style={{ maxWidth: 760, margin: "0 auto", fontFamily: "system-ui, sans-serif" }}>
      <WalletBar />
      <div style={{ padding: "0 20px 60px" }}>
        {status.reason === "unsupported" && (
          <div style={banner}>
            You're on an unsupported network. Use the dropdown above to switch to
            Anvil Local or Arbitrum Sepolia.
          </div>
        )}
        {status.reason === "not-deployed" && (
          <div style={banner}>
            The protocol isn't deployed on this network yet. Switch to Anvil
            Local for the working demo (Arbitrum Sepolia activates after the
            Step 8 deployment).
          </div>
        )}

        <ReadPanel />
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 20 }}>
          <VaultDeposit />
          <AmmSwap />
        </div>
        <GovernancePanel />
        <SubgraphPanel />

        <p style={footer}>
          Multi-network dApp. Contract addresses per chain live in{" "}
          <code>src/config/contracts.js</code>.
        </p>
      </div>
    </div>
  );
}

const banner = {
  background: "#fef3c7", border: "1px solid #f59e0b", color: "#92400e",
  padding: "12px 16px", borderRadius: 8, marginBottom: 20, fontSize: 14,
};
const footer = { marginTop: 40, fontSize: 12, color: "#9ca3af", textAlign: "center" };
