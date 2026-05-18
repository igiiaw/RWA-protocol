import { useState, useEffect } from "react";
import { useAccount, useWriteContract, usePublicClient } from "wagmi";
import { addressesFor } from "../config/contracts";
import { GOVERNOR_ABI, GOV_TOKEN_ABI, PROPOSAL_STATES } from "../config/abis";
import { formatError } from "../config/errors";
import { Card } from "./ReadPanel";
import { StatusLine } from "./VaultDeposit";

const STATE_COLORS = {
  Pending: "#6b7280", Active: "#1d4ed8", Canceled: "#9ca3af",
  Defeated: "#b91c1c", Succeeded: "#15803d", Queued: "#7c3aed",
  Expired: "#9ca3af", Executed: "#15803d",
};

export function GovernancePanel() {
  const { address, isConnected, chainId } = useAccount();
  const ADDRESSES = addressesFor(chainId);
  const publicClient = usePublicClient();
  const { writeContractAsync, isPending } = useWriteContract();

  const [proposals, setProposals] = useState([]);
  const [loading, setLoading] = useState(false);
  const [status, setStatus] = useState(null);

  // Discover proposals by scanning ProposalCreated logs from genesis.
  useEffect(() => {
    if (!isConnected || !publicClient) return;
    let cancelled = false;
    (async () => {
      setLoading(true);
      try {
        const logs = await publicClient.getContractEvents({
          address: ADDRESSES.governor,
          abi: GOVERNOR_ABI,
          eventName: "ProposalCreated",
          fromBlock: 0n,
          toBlock: "latest",
        });
        const enriched = [];
        for (const log of logs) {
          const id = log.args.proposalId;
          const [stateNum, voted, votes] = await Promise.all([
            publicClient.readContract({
              address: ADDRESSES.governor, abi: GOVERNOR_ABI,
              functionName: "state", args: [id],
            }),
            address ? publicClient.readContract({
              address: ADDRESSES.governor, abi: GOVERNOR_ABI,
              functionName: "hasVoted", args: [id, address],
            }) : Promise.resolve(false),
            publicClient.readContract({
              address: ADDRESSES.governor, abi: GOVERNOR_ABI,
              functionName: "proposalVotes", args: [id],
            }),
          ]);
          enriched.push({
            id,
            description: log.args.description,
            state: PROPOSAL_STATES[Number(stateNum)],
            hasVoted: voted,
            against: votes[0], forVotes: votes[1], abstain: votes[2],
          });
        }
        if (!cancelled) setProposals(enriched.reverse());
      } catch (e) {
        if (!cancelled) setStatus({ err: formatError(e) });
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();
    return () => { cancelled = true; };
  }, [isConnected, publicClient, address, isPending]);

  async function selfDelegate() {
    setStatus(null);
    try {
      setStatus({ info: "Delegating voting power to yourself…" });
      await writeContractAsync({
        address: ADDRESSES.governanceToken, abi: GOV_TOKEN_ABI,
        functionName: "delegate", args: [address],
      });
      setStatus({ ok: "Delegated. Voting power activates next block." });
    } catch (e) {
      setStatus({ err: formatError(e) });
    }
  }

  async function vote(id, support) {
    setStatus(null);
    try {
      setStatus({ info: "Submitting vote…" });
      await writeContractAsync({
        address: ADDRESSES.governor, abi: GOVERNOR_ABI,
        functionName: "castVote", args: [id, support],
      });
      setStatus({ ok: "Vote cast." });
    } catch (e) {
      setStatus({ err: formatError(e) });
    }
  }

  return (
    <Card title="Governance">
      <div style={{ marginBottom: 14 }}>
        <button
          style={btnGhost}
          disabled={!isConnected || isPending}
          onClick={selfDelegate}
        >
          Delegate voting power to myself
        </button>
      </div>

      {!isConnected && <p style={muted}>Connect to view proposals.</p>}
      {isConnected && loading && <p style={muted}>Scanning proposals…</p>}
      {isConnected && !loading && proposals.length === 0 && (
        <p style={muted}>No proposals found on this deployment yet.</p>
      )}

      {proposals.map((p) => (
        <div key={p.id.toString()} style={propRow}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <span style={{ fontWeight: 600, fontSize: 14 }}>
              {p.description?.slice(0, 60) || `Proposal ${p.id.toString().slice(0, 8)}…`}
            </span>
            <span style={{ ...badge, background: STATE_COLORS[p.state] || "#6b7280" }}>
              {p.state}
            </span>
          </div>
          <div style={{ fontSize: 12, color: "#6b7280", margin: "6px 0" }}>
            For: {p.forVotes.toString()} · Against: {p.against.toString()} · Abstain: {p.abstain.toString()}
          </div>
          {p.state === "Active" && !p.hasVoted && (
            <div style={{ display: "flex", gap: 8 }}>
              <button style={voteFor}    onClick={() => vote(p.id, 1)} disabled={isPending}>Vote For</button>
              <button style={voteAgainst} onClick={() => vote(p.id, 0)} disabled={isPending}>Vote Against</button>
              <button style={voteAbstain} onClick={() => vote(p.id, 2)} disabled={isPending}>Abstain</button>
            </div>
          )}
          {p.hasVoted && <span style={{ fontSize: 12, color: "#15803d" }}>✓ You voted</span>}
          {p.state !== "Active" && !p.hasVoted && (
            <span style={{ fontSize: 12, color: "#9ca3af" }}>Voting not open</span>
          )}
        </div>
      ))}

      <StatusLine status={status} />
    </Card>
  );
}

const muted = { color: "#9ca3af", fontSize: 14 };
const propRow = { border: "1px solid #e5e7eb", borderRadius: 8, padding: 12, marginBottom: 10 };
const badge = { color: "#fff", fontSize: 11, padding: "2px 8px", borderRadius: 999 };
const btnGhost = {
  background: "transparent", color: "#1d4ed8", border: "1px solid #1d4ed8",
  padding: "8px 12px", borderRadius: 8, cursor: "pointer", fontSize: 13,
};
const voteFor     = { background: "#15803d", color: "#fff", border: "none", padding: "6px 12px", borderRadius: 6, cursor: "pointer", fontSize: 13 };
const voteAgainst = { background: "#b91c1c", color: "#fff", border: "none", padding: "6px 12px", borderRadius: 6, cursor: "pointer", fontSize: 13 };
const voteAbstain = { background: "#6b7280", color: "#fff", border: "none", padding: "6px 12px", borderRadius: 6, cursor: "pointer", fontSize: 13 };
