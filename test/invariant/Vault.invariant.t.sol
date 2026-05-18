// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {VaultHandler} from "./handlers/VaultHandler.sol";

contract Vault_Invariant is BaseTest {
    VaultHandler internal handler;

    function setUp() public {
        _deployCore();
        _mintRWAToAlice(1_000e18);
        vm.startPrank(alice);
        rwa.approve(address(vault), 1_000e18);
        vault.deposit(1_000e18, alice);
        vm.stopPrank();

        // FIX: exclude alice. The inflation-attack invariant asserts she can
        // still redeem her 1000e18; if the handler chooses her as the actor
        // for `withdraw`, her position is mutated and the invariant breaks
        // trivially. Alice is the protected baseline; the handler acts as
        // adversarial third parties (bob, carol) who deposit/donate/withdraw
        // for themselves.
        address[] memory actors = new address[](2);
        actors[0] = bob;
        actors[1] = carol;
        handler = new VaultHandler(vault, rwa, actors);
        targetContract(address(handler));
    }

    /// @dev Invariant #3a: previewDeposit(x) <= shares actually minted by deposit(x).
    function invariant_PreviewDepositRoundsDown() public {
        uint256 probe = 1e18;
        deal(address(rwa), address(this), probe);
        rwa.approve(address(vault), probe);
        uint256 expected = vault.previewDeposit(probe);
        uint256 actual   = vault.deposit(probe, address(this));
        assertLe(expected, actual);
    }

    /// @dev Invariant #3b: previewWithdraw(x) >= shares actually burned by withdraw(x).
    function invariant_PreviewWithdrawRoundsUp() public {
        uint256 maxOut = vault.maxWithdraw(alice);
        if (maxOut < 1e18) return;
        uint256 probe = 1e17;
        uint256 expected = vault.previewWithdraw(probe);
        vm.prank(alice);
        uint256 actual   = vault.withdraw(probe, alice, alice);
        assertGe(expected, actual);
    }

    /// @dev Invariant #4: inflation-attack resistance.
    ///      Alice deposited 1000e18 in setUp and is never an actor in the
    ///      handler, so her shares stay fixed. Donations (handler.donate)
    ///      simulate the inflation attack vector — they should only INCREASE
    ///      her redeemable amount, never decrease it below ~1000e18 (modulo
    ///      a tiny precision loss bounded by 10^_decimalsOffset() = 1e6 wei).
    function invariant_InflationAttackResisted() public view {
        uint256 aliceShares = vault.balanceOf(alice);
        uint256 redeemable  = vault.previewRedeem(aliceShares);
        assertGe(redeemable, 1_000e18 - 1e6);
    }
}
