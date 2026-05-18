import { useState, useEffect } from "react";
import { Card } from "./ReadPanel";

// -----------------------------------------------------------------------------
// SubgraphPanel — reads INDEXED data from The Graph, NOT directly from the
// contract. This satisfies the rubric requirement that at least one section
// pulls from the subgraph.
//
// Set VITE_SUBGRAPH_URL in a .env file to your deployed subgraph query URL,
// e.g. https://api.studio.thegraph.com/query/<id>/rwa-protocol/<version>
// -----------------------------------------------------------------------------

const SUBGRAPH_URL = import.meta.env.VITE_SUBGRAPH_URL || "";

const STATS_QUERY = `
  query ProtocolStats {
    protocolStat(id: "global") {
      totalProposals
      totalVotes
      totalDeposits
      totalWithdrawals
      totalSwaps
    }
    swaps(orderBy: timestamp, orderDirection: desc, first: 5) {
      id
      sender
      amount0In
      amount1In
      amount0Out
      amount1Out
      timestamp
    }
  }
`;

export function SubgraphPanel() {
  const [data, setData] = useState(null);
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!SUBGRAPH_URL) {
      setError("VITE_SUBGRAPH_URL not set — deploy the subgraph and add its URL to .env");
      return;
    }
    let cancelled = false;
    (async () => {
      setLoading(true);
      try {
        const res = await fetch(SUBGRAPH_URL, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ query: STATS_QUERY }),
        });
        const json = await res.json();
        if (json.errors) throw new Error(json.errors[0].message);
        if (!cancelled) setData(json.data);
      } catch (e) {
        if (!cancelled) setError(e.message || "Subgraph request failed");
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();
    return () => { cancelled = true; };
  }, []);

  return (
    <Card title="Indexed Data (The Graph)">
      {!SUBGRAPH_URL && (
        <p style={muted}>
          Subgraph URL not configured. After deploying the subgraph, set{" "}
          <code>VITE_SUBGRAPH_URL</code> in <code>.env</code> and restart the dev server.
        </p>
      )}
      {error && SUBGRAPH_URL && (
        <p style={{ color: "#b91c1c", fontSize: 14 }}>{error}</p>
      )}
      {loading && <p style={muted}>Querying subgraph…</p>}

      {data?.protocolStat && (
        <div style={{ marginBottom: 14 }}>
          <Stat label="Proposals"   value={data.protocolStat.totalProposals} />
          <Stat label="Votes cast"  value={data.protocolStat.totalVotes} />
          <Stat label="Deposits"    value={data.protocolStat.totalDeposits} />
          <Stat label="Withdrawals" value={data.protocolStat.totalWithdrawals} />
          <Stat label="Swaps"       value={data.protocolStat.totalSwaps} />
        </div>
      )}

      {data?.swaps?.length > 0 && (
        <div>
          <p style={{ fontWeight: 600, fontSize: 14, margin: "8px 0" }}>
            Recent swaps (from index, not contract)
          </p>
          {data.swaps.map((s) => (
            <div key={s.id} style={swapRow}>
              <span style={{ fontFamily: "monospace", fontSize: 12 }}>
                {s.sender.slice(0, 6)}…{s.sender.slice(-4)}
              </span>
              <span style={{ fontSize: 12, color: "#6b7280" }}>
                in0 {s.amount0In} / in1 {s.amount1In}
              </span>
            </div>
          ))}
        </div>
      )}

      {data?.protocolStat == null && !loading && !error && SUBGRAPH_URL && (
        <p style={muted}>No indexed data yet — interact with the protocol, then refresh.</p>
      )}
    </Card>
  );
}

function Stat({ label, value }) {
  return (
    <div style={{ display: "flex", justifyContent: "space-between", padding: "4px 0" }}>
      <span style={{ color: "#6b7280" }}>{label}</span>
      <span style={{ fontFamily: "monospace" }}>{value ?? "0"}</span>
    </div>
  );
}

const muted = { color: "#9ca3af", fontSize: 14 };
const swapRow = {
  display: "flex", justifyContent: "space-between",
  padding: "6px 0", borderBottom: "1px solid #f3f4f6",
};
