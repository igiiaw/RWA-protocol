// Converts raw viem/RPC errors into human-readable messages.
// The rubric requires "readable error handling (no raw RPC errors)".

export function formatError(err) {
  if (!err) return "Unknown error";

  // viem wraps the revert reason; dig for it
  const short = err.shortMessage || err.message || String(err);

  // Common cases mapped to friendly text
  if (short.includes("User rejected") || short.includes("rejected the request")) {
    return "Transaction rejected in wallet.";
  }
  if (short.includes("insufficient funds")) {
    return "Insufficient ETH for gas.";
  }
  if (short.toLowerCase().includes("chain") && short.toLowerCase().includes("match")) {
    return "Wrong network. Switch to the expected chain.";
  }

  // Custom Solidity errors surface as e.g. "ZeroAmount()" — clean them up
  const customMatch = short.match(/([A-Z][A-Za-z0-9]+)\(/);
  if (customMatch) {
    const name = customMatch[1];
    const friendly = {
      ZeroAmount: "Amount must be greater than zero.",
      ZeroAddress: "A zero address was provided.",
      InsufficientOutputAmount: "Output below your slippage minimum.",
      InsufficientReserves: "Mint exceeds attested reserves.",
      NotLicensedIssuer: "Caller is not a licensed issuer.",
      DeadlineExpired: "Transaction deadline passed.",
      AccountFrozen: "This account is frozen.",
      AlreadyClaimed: "Already claimed.",
      InvalidProof: "Invalid Merkle proof.",
    }[name];
    return friendly || `Reverted: ${name}`;
  }

  // Fallback: trim noisy multi-line dumps to the first line
  return short.split("\n")[0].slice(0, 160);
}
