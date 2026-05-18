// =============================================================================
// RWA Protocol subgraph mappings (AssemblyScript).
//
// Handlers for: ProposalCreated, VoteCast (Governor); Deposit, Withdraw
// (ERC-4626 Vault); Swap (AMM). Maintains a ProtocolStat singleton with
// running aggregate counters.
// =============================================================================

import { BigInt, Bytes } from "@graphprotocol/graph-ts";

import {
  ProposalCreated,
  VoteCast as VoteCastEvent,
} from "../generated/RWAGovernor/RWAGovernor";
import {
  Deposit as DepositEvent,
  Withdraw as WithdrawEvent,
} from "../generated/RWAVault/RWAVault";
import { Swap as SwapEvent } from "../generated/RWAmmPool/RWAmmPool";

import {
  Proposal,
  VoteCast,
  VaultDeposit,
  VaultWithdraw,
  Swap,
  ProtocolStat,
} from "../generated/schema";

const STAT_ID = "global";

function stats(): ProtocolStat {
  let s = ProtocolStat.load(STAT_ID);
  if (s == null) {
    s = new ProtocolStat(STAT_ID);
    s.totalProposals = BigInt.zero();
    s.totalVotes = BigInt.zero();
    s.totalDeposits = BigInt.zero();
    s.totalWithdrawals = BigInt.zero();
    s.totalSwaps = BigInt.zero();
    s.cumulativeAmount0In = BigInt.zero();
    s.cumulativeAmount1In = BigInt.zero();
  }
  return s as ProtocolStat;
}

function evId(txHash: Bytes, logIndex: BigInt): string {
  return txHash.toHexString() + "-" + logIndex.toString();
}

// ---------------------------- Governor ---------------------------------------

export function handleProposalCreated(ev: ProposalCreated): void {
  let p = new Proposal(ev.params.proposalId.toString());
  p.proposer = ev.params.proposer;
  p.description = ev.params.description;
  p.voteStart = ev.params.voteStart;
  p.voteEnd = ev.params.voteEnd;
  p.createdAtBlock = ev.block.number;
  p.createdAtTx = ev.transaction.hash;
  p.forVotes = BigInt.zero();
  p.againstVotes = BigInt.zero();
  p.abstainVotes = BigInt.zero();
  p.save();

  let s = stats();
  s.totalProposals = s.totalProposals.plus(BigInt.fromI32(1));
  s.save();
}

export function handleVoteCast(ev: VoteCastEvent): void {
  let v = new VoteCast(evId(ev.transaction.hash, ev.logIndex));
  let proposalId = ev.params.proposalId.toString();
  v.proposal = proposalId;
  v.voter = ev.params.voter;
  v.support = ev.params.support;
  v.weight = ev.params.weight;
  v.reason = ev.params.reason;
  v.blockNumber = ev.block.number;
  v.timestamp = ev.block.timestamp;
  v.save();

  // Roll vote weight into the parent proposal's tallies.
  let p = Proposal.load(proposalId);
  if (p != null) {
    if (ev.params.support == 0) {
      p.againstVotes = p.againstVotes.plus(ev.params.weight);
    } else if (ev.params.support == 1) {
      p.forVotes = p.forVotes.plus(ev.params.weight);
    } else {
      p.abstainVotes = p.abstainVotes.plus(ev.params.weight);
    }
    p.save();
  }

  let s = stats();
  s.totalVotes = s.totalVotes.plus(BigInt.fromI32(1));
  s.save();
}

// ------------------------------ Vault ----------------------------------------

export function handleVaultDeposit(ev: DepositEvent): void {
  let d = new VaultDeposit(evId(ev.transaction.hash, ev.logIndex));
  d.sender = ev.params.sender;
  d.owner = ev.params.owner;
  d.assets = ev.params.assets;
  d.shares = ev.params.shares;
  d.blockNumber = ev.block.number;
  d.timestamp = ev.block.timestamp;
  d.save();

  let s = stats();
  s.totalDeposits = s.totalDeposits.plus(BigInt.fromI32(1));
  s.save();
}

export function handleVaultWithdraw(ev: WithdrawEvent): void {
  let w = new VaultWithdraw(evId(ev.transaction.hash, ev.logIndex));
  w.sender = ev.params.sender;
  w.receiver = ev.params.receiver;
  w.owner = ev.params.owner;
  w.assets = ev.params.assets;
  w.shares = ev.params.shares;
  w.blockNumber = ev.block.number;
  w.timestamp = ev.block.timestamp;
  w.save();

  let s = stats();
  s.totalWithdrawals = s.totalWithdrawals.plus(BigInt.fromI32(1));
  s.save();
}

// ------------------------------- AMM -----------------------------------------

export function handleSwap(ev: SwapEvent): void {
  let sw = new Swap(evId(ev.transaction.hash, ev.logIndex));
  sw.sender = ev.params.sender;
  sw.to = ev.params.to;
  sw.amount0In = ev.params.amount0In;
  sw.amount1In = ev.params.amount1In;
  sw.amount0Out = ev.params.amount0Out;
  sw.amount1Out = ev.params.amount1Out;
  sw.blockNumber = ev.block.number;
  sw.timestamp = ev.block.timestamp;
  sw.save();

  let s = stats();
  s.totalSwaps = s.totalSwaps.plus(BigInt.fromI32(1));
  s.cumulativeAmount0In = s.cumulativeAmount0In.plus(ev.params.amount0In);
  s.cumulativeAmount1In = s.cumulativeAmount1In.plus(ev.params.amount1In);
  s.save();
}
