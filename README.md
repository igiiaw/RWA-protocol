# RWA Protocol

Final project for Blockchain Technologies 2.

This project is a full-stack decentralized protocol for Real-World Asset (RWA) tokenization. It includes an asset-backed ERC-20 token, issuer licensing, ERC-4626 vault, custom AMM, oracle integration, DAO governance, frontend, subgraph, tests, audit, and L2 deployment.

## Team

| Student | Main Responsibility |
| --- | --- |
| netizenda | Smart contracts, deployment, governance |
| Wakawakaren | Frontend, subgraph, AMM/vault integration |
| igiiaw | Testing, security audit, reports |

## Main Features

- Upgradeable `RWAToken` using UUPS proxy pattern
- `IssuerLicenseNFT` for role-gated minting
- ERC-4626 `RWAVault`
- Custom constant-product AMM with 0.3% fee
- `PriceOracle` with staleness checks
- OpenZeppelin Governor + Timelock governance
- `AssetFactory` with CREATE, CREATE2, and Yul deployment logic
- React frontend dApp
- The Graph subgraph configuration
- Foundry test suite with unit, fuzz, invariant, fork, and security case-study tests

## Deployed Network

The protocol is deployed on Arbitrum Sepolia.

| Item | Value |
| --- | --- |
| Network | Arbitrum Sepolia |
| Chain ID | 421614 |
| Start Block | 10872187 |

## Verified Contracts

| Contract | Address |
| --- | --- |
| GovernanceToken | `0x9542e2Db6caE43438f3D3e567131769F125eE3Cd` |
| Timelock | `0x2D5111a9aBd9e7532c6b61A29Ad9482F02639382` |
| Governor | `0x4DcB8f58cFacec4EfA27C3b25e4f4ffe83071E29` |
| PriceOracle | `0xae4d7803fB2CA431FdCF3A65CCD6Bdf9D1E343c7` |
| IssuerLicenseNFT | `0xCa12EAA7E0fe1FD09a301A10D16eE2BEB70231ba` |
| RWAToken Proxy | `0xa29c1467A2cb08DF721BDDec4D9aa312e42d80B5` |
| RWAToken Implementation | `0x5190154a9C1a353919B95a0a6cBBd0340464c30f` |
| AssetFactory | `0x214f8fc5a361BCAf5a051D3582e45c8c7BF97d86` |
| WETH Mock | `0xBD9Ee482640E70226569A317b2F7F21502FF0Aa9` |
| RWAmmPool | `0xDda8187E31Fb73112B650aF9261a956aFc822B51` |
| RWAVault | `0x7C45F21f68505D710fc2A32Ba4D27F5fb29540fA` |
| RewardDistributor | `0xa834147D52d77E65fE52bFE58d8db84Dc16E21d6` |

The mock PoR feed, mock ETH/USD feed, and mock WETH token are used only for Arbitrum Sepolia testnet demonstration.

## Project Structure

```text
src/              Smart contracts
test/             Unit, fuzz, invariant, fork, and security tests
script/           Deployment and utility scripts
rwa-frontend/     Frontend dApp
subgraph/         The Graph subgraph configuration
docs/             Architecture, audit, deployment, and gas reports
coverage/         Coverage report
```

## Important Documents

| Document | Path |
| --- | --- |
| Architecture document | `docs/ARCHITECTURE.md` |
| Security audit report | `docs/SECURITY_AUDIT.docx` |
| Gas optimization report | `docs/GAS_REPORT.md` |
| Deployment report | `docs/DEPLOYMENT.md` |
| Post-deployment verification | `docs/POST_DEPLOYMENT_VERIFICATION.md` |
| Coverage report | `coverage/REPORT.md` |
| Slither report | `slither-report.txt` |
| Final presentation | `FINAL_PRESENTATION.pdf` |

## How to Run

Install dependencies:

```bash
forge install
```

Build contracts:

```bash
forge build
```

Run all tests:

```bash
forge test -vv
```

Run coverage:

```bash
bash script/coverage.sh
```

Run Slither:

```bash
python -m slither . --exclude-dependencies --exclude-low --exclude-informational
```

## Final Test Results

Final local results:

```text
176 tests passed
0 failed
Line coverage above 90%
Slither High/Medium findings: 0
```