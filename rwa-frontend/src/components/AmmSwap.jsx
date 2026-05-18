import { useState } from "react";
import { useAccount, useWriteContract, useReadContract, useReadContracts } from "wagmi";
import { parseUnits, formatUnits } from "viem";
import { addressesFor } from "../config/contracts";
import { ERC20_ABI, AMM_ABI } from "../config/abis";
import { formatError } from "../config/errors";
import { Card } from "./ReadPanel";
import { StatusLine } from "./VaultDeposit";

export function AmmSwap() {
  const { address, isConnected, chainId } = useAccount();
  const ADDRESSES = addressesFor(chainId);
  const [amount, setAmount] = useState("");
  const [status, setStatus] = useState(null);
  const { writeContractAsync, isPending } = useWriteContract();

  const tokenIn = ADDRESSES.rwaToken; // swapping RWA -> WETH

  const { data: poolData } = useReadContracts({
    contracts: [
      { address: ADDRESSES.rwammPool, abi: AMM_ABI, functionName: "getReserves" },
      { address: ADDRESSES.rwammPool, abi: AMM_ABI, functionName: "token0" },
    ],
    query: { enabled: isConnected, refetchInterval: 5000 },
  });

  const { data: allowance } = useReadContract({
    address: tokenIn, abi: ERC20_ABI, functionName: "allowance",
    args: [address, ADDRESSES.rwammPool],
    query: { enabled: isConnected && !!address, refetchInterval: 4000 },
  });

  // Resolve reserves in the swap direction (RWA in, WETH out).
  let reserveIn = 0n, reserveOut = 0n, poolEmpty = true;
  if (poolData?.[0]?.result && poolData?.[1]?.result) {
    const [r0, r1] = poolData[0].result;
    const token0 = poolData[1].result;
    const inIsToken0 = token0.toLowerCase() === tokenIn.toLowerCase();
    reserveIn  = inIsToken0 ? r0 : r1;
    reserveOut = inIsToken0 ? r1 : r0;
    poolEmpty = reserveIn === 0n || reserveOut === 0n;
  }

  // Ask the CONTRACT for the quote (authoritative x*y=k with the 0.3% fee).
  let parsedIn = 0n;
  try { parsedIn = parseUnits(amount || "0", 18); } catch { parsedIn = 0n; }

  const { data: onchainQuote } = useReadContract({
    address: ADDRESSES.rwammPool, abi: AMM_ABI, functionName: "getAmountOut",
    args: [parsedIn, reserveIn, reserveOut],
    query: {
      enabled: isConnected && !poolEmpty && parsedIn > 0n,
      refetchInterval: 5000,
    },
  });

  const quote = onchainQuote ?? 0n;

  async function handleSwap() {
    setStatus(null);
    try {
      if (poolEmpty) {
        setStatus({ err: "Pool has no liquidity on this network. Run SeedDemo.s.sol first." });
        return;
      }
      const wei = parsedIn;
      if (wei === 0n) { setStatus({ err: "Enter an amount greater than zero." }); return; }
      if (wei > reserveIn) {
        setStatus({ err: "Amount exceeds pool liquidity. Try a smaller swap." });
        return;
      }
      if (quote === 0n) {
        setStatus({ err: "Quote is zero — amount too small for this pool." });
        return;
      }

      if ((allowance ?? 0n) < wei) {
        setStatus({ info: "Approving pool to spend RWA…" });
        await writeContractAsync({
          address: tokenIn, abi: ERC20_ABI, functionName: "approve",
          args: [ADDRESSES.rwammPool, wei],
        });
      }

      const minOut = (quote * 99n) / 100n; // 1% slippage tolerance
      const deadline = BigInt(Math.floor(Date.now() / 1000) + 600);

      setStatus({ info: "Swapping…" });
      await writeContractAsync({
        address: ADDRESSES.rwammPool, abi: AMM_ABI, functionName: "swap",
        args: [wei, minOut, tokenIn, address, deadline],
      });
      setStatus({ ok: `Swapped ${amount} RWA for ~${fmt(quote)} WETH.` });
      setAmount("");
    } catch (e) {
      setStatus({ err: formatError(e) });
    }
  }

  return (
    <Card title="AMM — Swap RWA → WETH">
      <input
        style={input}
        placeholder="Amount of RWA to swap"
        value={amount}
        onChange={(e) => setAmount(e.target.value)}
        disabled={!isConnected || isPending}
      />

      {poolEmpty && isConnected && (
        <p style={{ fontSize: 13, color: "#b45309", margin: "0 0 10px" }}>
          Pool has no liquidity yet. Run <code>SeedDemo.s.sol</code> to add it.
        </p>
      )}

      {!poolEmpty && (
        <p style={{ fontSize: 12, color: "#9ca3af", margin: "0 0 6px" }}>
          Pool reserves: {fmt(reserveIn)} RWA / {fmt(reserveOut)} WETH
        </p>
      )}

      {!poolEmpty && parsedIn > 0n && (
        <p style={{ fontSize: 13, color: "#6b7280", margin: "0 0 10px" }}>
          Estimated output: <b>{fmt(quote)} WETH</b>{" "}
          {quote === 0n ? "(amount too small)" : "(1% slippage applied on submit)"}
        </p>
      )}

      <button
        style={btn}
        disabled={!isConnected || isPending || !amount || poolEmpty}
        onClick={handleSwap}
      >
        {isPending ? "Working…" : "Approve & Swap"}
      </button>
      <StatusLine status={status} />
    </Card>
  );
}

function fmt(v) {
  if (v == null) return "0";
  return Number(formatUnits(v, 18)).toLocaleString(undefined, { maximumFractionDigits: 6 });
}

const input = {
  width: "100%", padding: "10px 12px", borderRadius: 8, border: "1px solid #d1d5db",
  marginBottom: 10, fontSize: 14, boxSizing: "border-box",
};
const btn = {
  width: "100%", background: "#1d4ed8", color: "#fff", border: "none",
  padding: "10px", borderRadius: 8, cursor: "pointer", fontSize: 14,
};
