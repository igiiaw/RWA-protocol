# Post-Deployment Verification

Network: Arbitrum Sepolia  
Chain ID: 421614

---

## Deployed Contracts

| Contract | Address |
| --- | --- |
| GovernanceToken | `0x9542e2Db6caE43438f3D3e567131769F125eE3Cd` |
| Timelock | `0x2D5111a9aBd9e7532c6b61A29Ad9482F02639382` |
| Governor | `0x4DcB8f58cFacec4EfA27C3b25e4f4ffe83071E29` |
| RWAToken Proxy | `0xa29c1467A2cb08DF721BDDec4D9aa312e42d80B5` |
| RWAmmPool | `0xDda8187E31Fb73112B650aF9261a956aFc822B51` |
| RWAVault | `0x7C45F21f68505D710fc2A32Ba4D27F5fb29540fA` |
| RewardDistributor | `0xa834147D52d77E65fE52bFE58d8db84Dc16E21d6` |

---

## On-chain Checks

### Timelock minimum delay

```text
172800 [1.728e5]
```

Expected: 172800 seconds = 2 days

### Governor voting delay

```text
7200
```

Expected: 7200 blocks

### Governor voting period

```text
50400 [5.04e4]
```

Expected: 50400 blocks

### Governor quorum numerator

```text
4
```

Expected: 4

### Governor proposal threshold

```text
1000000000000000000000000 [1e24]
```

Expected: 1,000,000 GOV tokens, equal to 1% of the 100,000,000 GOV initial supply.