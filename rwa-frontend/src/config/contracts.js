// ---------------------------------------------------------------------------
// SINGLE SOURCE OF TRUTH for chains + contract addresses.
//
// Two networks with an in-UI switcher:
//   - Anvil   (chainId 31337)   — local demo, works today
//   - Arbitrum Sepolia (421614) — fill addresses after Step 8 deploys there
// ---------------------------------------------------------------------------

import { defineChain } from "viem";
import { arbitrumSepolia } from "wagmi/chains";

export const anvil = defineChain({
  id: 31337,
  name: "Anvil Local",
  nativeCurrency: { name: "Ether", symbol: "ETH", decimals: 18 },
  rpcUrls: { default: { http: ["http://127.0.0.1:8545"] } },
});

export { arbitrumSepolia };

export const SUPPORTED_CHAINS = [anvil, arbitrumSepolia];

export const ADDRESS_BOOK = {
  // ---- Anvil (31337) — live today ----
  31337: {
    governanceToken:   "0x322813Fd9A801c5507c9de605d63CEA4f2CE6c44",
    timelock:          "0xa85233C63b9Ee964Add6F2cffe00Fd84eb32338f",
    governor:          "0x4A679253410272dd5232B3Ff7cF5dbB88f295319",
    priceOracle:       "0xa82fF9aFd8f496c3d6ac40E2a0F282E47488CFc9",
    issuerLicense:     "0x1613beB3B2C4f22Ee086B2b38C1476A3cE7f78E8",
    rwaToken:          "0xf5059a5D33d5853360D16C683c16e67980206f36",
    assetFactory:      "0x95401dc811bb5740090279Ba06cfA8fcF6113778",
    weth:              "0x998abeb3E57409262aE5b751f60747921B33613E",
    rwammPool:         "0x70e0bA845a1A0F2DA3359C97E0285013525FFC49",
    rwaVault:          "0x4826533B4897376654Bb4d4AD88B7faFD0C98528",
    rewardDistributor: "0x99bbA657f2BbC93c02D617f8bA121cB8Fc104Acf",
  },

  // ---- Arbitrum Sepolia (421614) — PLACEHOLDERS, fill after Step 8 ----
  421614: {
    governanceToken:   "0x0000000000000000000000000000000000000000",
    timelock:          "0x0000000000000000000000000000000000000000",
    governor:          "0x0000000000000000000000000000000000000000",
    priceOracle:       "0x0000000000000000000000000000000000000000",
    issuerLicense:     "0x0000000000000000000000000000000000000000",
    rwaToken:          "0x0000000000000000000000000000000000000000",
    assetFactory:      "0x0000000000000000000000000000000000000000",
    weth:              "0x0000000000000000000000000000000000000000",
    rwammPool:         "0x0000000000000000000000000000000000000000",
    rwaVault:          "0x0000000000000000000000000000000000000000",
    rewardDistributor: "0x0000000000000000000000000000000000000000",
  },
};

// Resolve the address book for whichever chain the wallet is on.
// Falls back to Anvil so the UI never crashes on an unknown chain.
export function addressesFor(chainId) {
  return ADDRESS_BOOK[chainId] ?? ADDRESS_BOOK[31337];
}

// True if the connected chain has real (non-zero) addresses configured.
export function isChainConfigured(chainId) {
  const book = ADDRESS_BOOK[chainId];
  if (!book) return false;
  return book.rwaToken !== "0x0000000000000000000000000000000000000000";
}
