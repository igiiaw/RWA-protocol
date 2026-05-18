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

  // ---- Arbitrum Sepolia (421614) ----
  421614: {
    governanceToken:   "0x9542e2Db6caE43438f3D3e567131769F125eE3Cd",
    timelock:          "0x2D5111a9aBd9e7532c6b61A29Ad9482F02639382",
    governor:          "0x4DcB8f58cFacec4EfA27C3b25e4f4ffe83071E29",
    priceOracle:       "0xae4d7803fB2CA431FdCF3A65CCD6Bdf9D1E343c7",
    issuerLicense:     "0xCa12EAA7E0fe1FD09a301A10D16eE2BEB70231ba",
    rwaToken:          "0xa29c1467A2cb08DF721BDDec4D9aa312e42d80B5",
    assetFactory:      "0x214f8fc5a361BCAf5a051D3582e45c8c7BF97d86",
    weth:              "0xBD9Ee482640E70226569A317b2F7F21502FF0Aa9",
    rwammPool:         "0xDda8187E31Fb73112B650aF9261a956aFc822B51",
    rwaVault:          "0x7C45F21f68505D710fc2A32Ba4D27F5fb29540fA",
    rewardDistributor: "0xa834147D52d77E65fE52bFE58d8db84Dc16E21d6",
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