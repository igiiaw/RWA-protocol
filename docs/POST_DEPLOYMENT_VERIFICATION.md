# Post-Deployment Verification

Network: Arbitrum Sepolia  
Chain ID: 421614  

## Deployed Contracts

| Contract | Address |
|---|---|
| GovernanceToken | 0x9542e2Db6caE43438f3D3e567131769F125eE3Cd |
| Timelock | 0x2D5111a9aBd9e7532c6b61A29Ad9482F02639382 |
| Governor | 0x4DcB8f58cFacec4EfA27C3b25e4f4ffe83071E29 |
| RWAToken Proxy | 0xa29c1467A2cb08DF721BDDec4D9aa312e42d80B5 |
| RWAToken Implementation | 0x5190154a9C1a353919B95a0a6cBBd0340464c30f |
| RWAmmPool | 0xDda8187E31Fb73112B650aF9261a956aFc822B51 |
| RWAVault | 0x7C45F21f68505D710fc2A32Ba4D27F5fb29540fA |

## Verification Checks

### Timelock Delay
172800 [1.728e5]
\nExpected: 172800 seconds = 2 days
\n### Governor Voting Delay
7200
\nExpected: 7200 blocks
\n### Governor Voting Period
50400 [5.04e4]
\nExpected: 50400 blocks
\n### Proposal Threshold
1000000000000000000000000 [1e24]
\n### Quorum Numerator
4
\nExpected: 4%
