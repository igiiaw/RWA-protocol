import { useState } from "react";
import { useAccount, useWriteContract, useReadContract } from "wagmi";
import { parseUnits } from "viem";
import { addressesFor } from "../config/contracts";
import { ERC20_ABI, VAULT_ABI } from "../config/abis";
import { formatError } from "../config/errors";
import { Card } from "./ReadPanel";

export function VaultDeposit() {
  const { address, isConnected, chainId } = useAccount();
  const ADDRESSES = addressesFor(chainId);
  const [amount, setAmount] = useState("");
  const [status, setStatus] = useState(null);
  const { writeContractAsync, isPending } = useWriteContract();

  const { data: allowance } = useReadContract({
    address: ADDRESSES.rwaToken, abi: ERC20_ABI, functionName: "allowance",
    args: [address, ADDRESSES.rwaVault],
    query: { enabled: isConnected && !!address, refetchInterval: 4000 },
  });

  async function handleDeposit() {
    setStatus(null);
    try {
      const wei = parseUnits(amount || "0", 18);
      if (wei === 0n) { setStatus({ err: "Enter an amount greater than zero." }); return; }

      if ((allowance ?? 0n) < wei) {
        setStatus({ info: "Approving vault to spend RWA…" });
        await writeContractAsync({
          address: ADDRESSES.rwaToken, abi: ERC20_ABI, functionName: "approve",
          args: [ADDRESSES.rwaVault, wei],
        });
      }
      setStatus({ info: "Depositing…" });
      await writeContractAsync({
        address: ADDRESSES.rwaVault, abi: VAULT_ABI, functionName: "deposit",
        args: [wei, address],
      });
      setStatus({ ok: `Deposited ${amount} RWA into the vault.` });
      setAmount("");
    } catch (e) {
      setStatus({ err: formatError(e) });
    }
  }

  return (
    <Card title="Vault — Deposit RWA">
      <input
        style={input}
        placeholder="Amount of RWA"
        value={amount}
        onChange={(e) => setAmount(e.target.value)}
        disabled={!isConnected || isPending}
      />
      <button
        style={btn}
        disabled={!isConnected || isPending || !amount}
        onClick={handleDeposit}
      >
        {isPending ? "Working…" : "Approve & Deposit"}
      </button>
      <StatusLine status={status} />
    </Card>
  );
}

export function StatusLine({ status }) {
  if (!status) return null;
  const color = status.err ? "#b91c1c" : status.ok ? "#15803d" : "#6b7280";
  const text = status.err || status.ok || status.info;
  return <p style={{ marginTop: 10, fontSize: 14, color }}>{text}</p>;
}

const input = {
  width: "100%", padding: "10px 12px", borderRadius: 8, border: "1px solid #d1d5db",
  marginBottom: 10, fontSize: 14, boxSizing: "border-box",
};
const btn = {
  width: "100%", background: "#1d4ed8", color: "#fff", border: "none",
  padding: "10px", borderRadius: 8, cursor: "pointer", fontSize: 14,
};
