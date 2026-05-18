// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";

import {RWAToken}        from "src/tokens/RWAToken.sol";
import {RWAmmPool}       from "src/amm/RWAmmPool.sol";
import {GovernanceToken} from "src/governance/GovernanceToken.sol";
import {RWAGovernor}     from "src/governance/RWAGovernor.sol";
import {MerkleAirdrop}   from "src/airdrop/MerkleAirdrop.sol";

interface IMintableWETH {
    function mint(address to, uint256 amt) external;
    function approve(address spender, uint256 amt) external returns (bool);
}

/// @notice Post-deploy demo seeding. Run AFTER Deploy.s.sol against the same
///         Anvil session. Makes the frontend fully clickable:
///           1. Mints RWA to the demo wallet (Anvil account 0)
///           2. Seeds the AMM pool with RWA + WETH liquidity (swap now works)
///           3. Self-delegates gov voting power
///           4. Creates a live governance proposal (shows up in the UI)
///
/// Usage (Anvil running, Deploy.s.sol already run):
///   forge script script/SeedDemo.s.sol \
///     --rpc-url http://127.0.0.1:8545 \
///     --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
///     --broadcast
///
/// IMPORTANT: paste your *current* deployed addresses below. They are the
/// deterministic Anvil addresses from a fresh Deploy.s.sol run; if yours
/// differ (you ran other txs first), copy them from the Deploy output.
contract SeedDemo is Script {
    // ---- Demo actors (Anvil defaults) ----
    address constant DEMO     = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266; // account 0 (deployer + demo wallet)
    address constant ISSUER1  = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8; // account 1 (licensed issuer)
    uint256 constant ISSUER1_PK = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;

    // ---- Deployed addresses (deterministic for fresh Anvil + Deploy.s.sol) ----
    address constant RWA       = 0x95401dc811bb5740090279Ba06cfA8fcF6113778;
    address constant WETH      = 0x70e0bA845a1A0F2DA3359C97E0285013525FFC49;
    address constant POOL      = 0x4826533B4897376654Bb4d4AD88B7faFD0C98528;
    address constant GOV_TOKEN = 0xa85233C63b9Ee964Add6F2cffe00Fd84eb32338f;
    address constant GOVERNOR  = 0x7a2088a1bFc9d81c55368AE168C2C02570cB814F;

    function run() external {
        // ---- 1. Mint RWA to the demo wallet (issuer-gated, so use ISSUER1) ----
        vm.startBroadcast(ISSUER1_PK);
        RWAToken(RWA).mint(DEMO, 50_000e18);   // demo wallet trading balance
        RWAToken(RWA).mint(ISSUER1, 50_000e18); // issuer keeps some for LP
        vm.stopBroadcast();

        // ---- 2. Seed the AMM pool with liquidity (as ISSUER1) ----
        // The pool sorts token0/token1 by address (Uniswap-style). We must NOT
        // assume RWA == token0. Read token0() and order the amounts to match.
        // We want a 10,000 RWA : 10 WETH pool (price ~1000 RWA/WETH).
        vm.startBroadcast(ISSUER1_PK);
        IMintableWETH(WETH).mint(ISSUER1, 20e18);

        address t0 = address(RWAmmPool(POOL).token0());
        bool rwaIsToken0 = (t0 == RWA);

        uint256 rwaAmt  = 10_000e18;
        uint256 wethAmt = 10e18;

        // Approve generously on BOTH tokens so ordering can't cause an
        // allowance mismatch regardless of which is token0.
        RWAToken(RWA).approve(POOL, type(uint256).max);
        IMintableWETH(WETH).approve(POOL, type(uint256).max);

        // addLiquidity takes (amount0Desired, amount1Desired) keyed to
        // token0/token1, so pass them in the pool's canonical order.
        (uint256 amount0, uint256 amount1) = rwaIsToken0
            ? (rwaAmt, wethAmt)
            : (wethAmt, rwaAmt);

        RWAmmPool(POOL).addLiquidity(
            amount0,
            amount1,
            0, 0,                 // mins (demo: no slippage guard)
            ISSUER1,              // LP tokens to issuer
            block.timestamp + 3600 // deadline
        );
        vm.stopBroadcast();

        // ---- 3. Self-delegate the demo wallet's gov voting power ----
        vm.startBroadcast(DEMO);
        GovernanceToken(GOV_TOKEN).delegate(DEMO);
        vm.stopBroadcast();

        // NOTE: creating a live governance proposal here was removed. The
        // proposer must hold >=1% voting power as a FINALIZED past checkpoint,
        // and the delegation above only finalizes after its block is mined.
        // In a forge-script broadcast that timing is awkward to guarantee.
        // The full proposal lifecycle is already proven by the
        // Governance_FullLifecycle test. To demo a live proposal in the UI,
        // create one manually after seeding (see README), once the delegation
        // block is mined.

        console2.log("==========================================");
        console2.log(" DEMO SEEDED");
        console2.log("==========================================");
        console2.log("Demo wallet RWA balance : 50000e18");
        console2.log("AMM pool liquidity      : 10000 RWA / 10 WETH");
        console2.log("Voting power delegated  : yes");
        console2.log("==========================================");
        console2.log("Refresh the frontend. The swap and vault deposit now");
        console2.log("work. Governance shows no proposals (none created on");
        console2.log("this chain) - the lifecycle is covered by the test");
        console2.log("suite (Governance_FullLifecycle).");
        console2.log("==========================================");
    }
}
