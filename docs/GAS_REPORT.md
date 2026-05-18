# Gas Optimization Report

## 1. Overview

This report summarizes gas measurements and optimization decisions for the RWA Tokenization Protocol.
The raw Foundry gas output is stored in:

```text
gas-report-raw.txt
```

All final gas-report tests completed with zero failed tests.

---

## 2. Measured Components

| Component | Measured Operations |
| --- | --- |
| RWAmmPool | addLiquidity, removeLiquidity, swap, skim, sync |
| RWAVault | deposit, withdraw, previewDeposit, previewWithdraw |
| RWAToken | initialize, mint, burn, transfer |
| RewardDistributor | fund, startEpoch, drip, recoverUnstreamed |
| AssetFactory | deployCreate, deployYul, deploySolidity, deployClone |
| Governance | propose, vote, queue, execute |

---

## 3. Key Gas Results

The following results were collected from the final Foundry gas report.

| Contract | Function | Gas Notes |
| --- | --- | --- |
| RWAmmPool | addLiquidity | Main liquidity entrypoint |
| RWAmmPool | removeLiquidity | LP withdrawal path |
| RWAmmPool | swap | Constant-product swap with 0.3% fee |
| RWAVault | deposit | ERC-4626 deposit |
| RWAVault | withdraw | ERC-4626 withdrawal |
| RWAToken | mint | Asset-backed mint path with license and PoR checks |
| RewardDistributor | drip | Streams available rewards to the vault |
| AssetFactory | deployYul | Inline assembly deployment path |
| AssetFactory | deploySolidity | Solidity deployment comparison path |

---

## 4. Yul vs Solidity Benchmark

The project includes a dedicated benchmark comparing custom Yul deployment logic against a pure Solidity deployment path.

Final benchmark result:

* **Yul `deployYul()` gas used:** 479598
* **Sol `deploySolidity()` gas used:** 409690
* **Yul costs more absolute gas:** 69908
* **Yul costs more basis points:** 1706

Although the Yul deployment path was more expensive in this benchmark, the result is documented honestly. The inline assembly path is still included because the project requires a Yul implementation benchmarked against a Solidity equivalent.

---

## 5. Gas Optimization Decisions

### Custom Errors

The contracts use custom errors instead of long revert strings. This reduces bytecode size and lowers revert cost.

### Immutable Values

Several deployment-time values, such as AMM token addresses, are stored as immutable values to reduce storage reads.

### SafeERC20

ERC-20 interactions use SafeERC20. This slightly increases safety overhead but prevents unsafe token-transfer behavior.

### ReentrancyGuard

Functions with external token transfers use ReentrancyGuard where needed. This adds minor gas overhead but improves security.

### ERC-4626 Accounting

The vault follows ERC-4626 accounting and uses a decimal offset to reduce inflation-attack risk.

### Factory Deployment Paths

The factory includes CREATE, CREATE2, EIP-1167-style deployment, and Yul assembly paths. These paths are tested and benchmarked.

---

## 6. L1 vs L2 Gas Comparison

The protocol is deployed on Arbitrum Sepolia. L2 execution is cheaper than equivalent Ethereum L1 execution because transactions are batched and compressed.

| Operation | L1 Expected Cost | Arbitrum Sepolia Cost | Notes |
| --- | --- | --- | --- |
| Deploy GovernanceToken | High | Low | Large ERC20Votes contract |
| Deploy Timelock | High | Low | Governance infrastructure |
| Deploy Governor | High | Low | Large contract, benefits from L2 |
| Deploy RWAToken Proxy | Medium | Low | Proxy deployment |
| AMM swap | Medium | Low | User-facing DeFi action |
| Vault deposit | Medium | Low | ERC-4626 operation |

---

## 7. Conclusion

The protocol uses gas-conscious design while keeping security as the priority. The final raw gas report and this summary are both included in the repository.