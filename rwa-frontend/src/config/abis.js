// Minimal ABI fragments — only the functions/events the UI actually calls.
// Hand-written rather than importing full Foundry artifacts to keep the bundle
// small. If you add a UI feature that calls a new function, add its fragment here.

export const ERC20_ABI = [
  { type: "function", name: "balanceOf", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "decimals", stateMutability: "view",
    inputs: [], outputs: [{ type: "uint8" }] },
  { type: "function", name: "symbol", stateMutability: "view",
    inputs: [], outputs: [{ type: "string" }] },
  { type: "function", name: "approve", stateMutability: "nonpayable",
    inputs: [{ name: "spender", type: "address" }, { name: "amount", type: "uint256" }],
    outputs: [{ type: "bool" }] },
  { type: "function", name: "allowance", stateMutability: "view",
    inputs: [{ name: "owner", type: "address" }, { name: "spender", type: "address" }],
    outputs: [{ type: "uint256" }] },
];

export const GOV_TOKEN_ABI = [
  ...ERC20_ABI,
  { type: "function", name: "getVotes", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "delegate", stateMutability: "nonpayable",
    inputs: [{ name: "delegatee", type: "address" }], outputs: [] },
  { type: "function", name: "delegates", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }], outputs: [{ type: "address" }] },
];

export const VAULT_ABI = [
  { type: "function", name: "balanceOf", stateMutability: "view",
    inputs: [{ name: "account", type: "address" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "decimals", stateMutability: "view",
    inputs: [], outputs: [{ type: "uint8" }] },
  { type: "function", name: "deposit", stateMutability: "nonpayable",
    inputs: [{ name: "assets", type: "uint256" }, { name: "receiver", type: "address" }],
    outputs: [{ type: "uint256" }] },
  { type: "function", name: "previewDeposit", stateMutability: "view",
    inputs: [{ name: "assets", type: "uint256" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "maxWithdraw", stateMutability: "view",
    inputs: [{ name: "owner", type: "address" }], outputs: [{ type: "uint256" }] },
];

export const AMM_ABI = [
  { type: "function", name: "getReserves", stateMutability: "view", inputs: [],
    outputs: [{ type: "uint112" }, { type: "uint112" }, { type: "uint32" }] },
  { type: "function", name: "token0", stateMutability: "view", inputs: [],
    outputs: [{ type: "address" }] },
  { type: "function", name: "token1", stateMutability: "view", inputs: [],
    outputs: [{ type: "address" }] },
  { type: "function", name: "getAmountOut", stateMutability: "view",
    inputs: [{ name: "amountIn", type: "uint256" }, { name: "reserveIn", type: "uint256" },
             { name: "reserveOut", type: "uint256" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "swap", stateMutability: "nonpayable",
    inputs: [{ name: "amountIn", type: "uint256" }, { name: "amountOutMin", type: "uint256" },
             { name: "tokenIn", type: "address" }, { name: "to", type: "address" },
             { name: "deadline", type: "uint256" }], outputs: [{ type: "uint256" }] },
];

export const GOVERNOR_ABI = [
  { type: "function", name: "state", stateMutability: "view",
    inputs: [{ name: "proposalId", type: "uint256" }], outputs: [{ type: "uint8" }] },
  { type: "function", name: "castVote", stateMutability: "nonpayable",
    inputs: [{ name: "proposalId", type: "uint256" }, { name: "support", type: "uint8" }],
    outputs: [{ type: "uint256" }] },
  { type: "function", name: "hasVoted", stateMutability: "view",
    inputs: [{ name: "proposalId", type: "uint256" }, { name: "account", type: "address" }],
    outputs: [{ type: "bool" }] },
  { type: "function", name: "proposalVotes", stateMutability: "view",
    inputs: [{ name: "proposalId", type: "uint256" }],
    outputs: [{ name: "against", type: "uint256" }, { name: "forVotes", type: "uint256" },
              { name: "abstain", type: "uint256" }] },
  { type: "event", name: "ProposalCreated", inputs: [
    { name: "proposalId", type: "uint256", indexed: false },
    { name: "proposer", type: "address", indexed: false },
    { name: "targets", type: "address[]", indexed: false },
    { name: "values", type: "uint256[]", indexed: false },
    { name: "signatures", type: "string[]", indexed: false },
    { name: "calldatas", type: "bytes[]", indexed: false },
    { name: "voteStart", type: "uint256", indexed: false },
    { name: "voteEnd", type: "uint256", indexed: false },
    { name: "description", type: "string", indexed: false },
  ] },
];

// OZ Governor ProposalState enum
export const PROPOSAL_STATES = [
  "Pending", "Active", "Canceled", "Defeated",
  "Succeeded", "Queued", "Expired", "Executed",
];
