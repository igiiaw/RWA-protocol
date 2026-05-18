// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}      from "../helpers/BaseTest.sol";
import {RWAVault}      from "src/vault/RWAVault.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

contract RWAVault_Unit is BaseTest {
    function setUp() public {
        _deployCore();
        _mintRWAToAlice(10_000e18);
        vm.prank(alice);
        rwa.approve(address(vault), type(uint256).max);
    }

    function test_Deposit_MintsShares() public {
        vm.prank(alice);
        uint256 shares = vault.deposit(1_000e18, alice);
        assertGt(shares, 0);
        assertEq(vault.balanceOf(alice), shares);
        assertEq(rwa.balanceOf(address(vault)), 1_000e18);
    }

    function test_Withdraw_BurnsShares() public {
        vm.startPrank(alice);
        uint256 shares = vault.deposit(1_000e18, alice);
        uint256 returnedShares = vault.withdraw(500e18, alice, alice);
        vm.stopPrank();

        assertGt(returnedShares, 0);
        assertLt(vault.balanceOf(alice), shares); // remaining < original
        assertEq(rwa.balanceOf(alice), 9_500e18); // 10_000 - 1_000 + 500
    }

    function test_DecimalsOffset_Is6() public view {
        // _decimalsOffset() = 6 → share decimals = asset decimals + 6 = 18 + 6 = 24
        assertEq(vault.decimals(), 24);
    }

    function test_Decimals_Is24() public view {
        // Same check via the public decimals() ERC20 method on the vault token
        assertEq(vault.decimals(), 24);
    }

    function test_PreviewDeposit_LessThanOrEqualDeposit() public {
        uint256 amount = 1_000e18;
        uint256 preview = vault.previewDeposit(amount);
        vm.prank(alice);
        uint256 actual = vault.deposit(amount, alice);
        assertLe(preview, actual);
    }

    function test_PreviewWithdraw_GreaterThanOrEqualWithdraw() public {
        vm.prank(alice);
        vault.deposit(1_000e18, alice);

        uint256 probe = 100e18;
        uint256 preview = vault.previewWithdraw(probe);
        vm.prank(alice);
        uint256 actual = vault.withdraw(probe, alice, alice);
        assertGe(preview, actual);
    }

    function test_NotifyRewardAmount_RevertWhenNotDistributor() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, vault.DISTRIBUTOR_ROLE()
        ));
        vm.prank(attacker);
        vault.notifyRewardAmount(1e18);
    }

    function test_NotifyRewardAmount_EmitsEvent() public {
        // Distributor was granted DISTRIBUTOR_ROLE in BaseTest setUp
        vm.expectEmit(true, false, false, false, address(vault));
        emit RWAVault.RewardNotified(address(distributor), 1e18, 0);
        vm.prank(address(distributor));
        vault.notifyRewardAmount(1e18);
    }
}
