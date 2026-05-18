// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest} from "../helpers/BaseTest.sol";

contract VaultDeposit_Fuzz is BaseTest {
    function setUp() public { _deployCore(); }

    function testFuzz_DepositMintsExpectedShares(uint256 amount) public {
        amount = bound(amount, 1e9, 100_000e18);
        _mintRWAToAlice(amount);
        vm.startPrank(alice);
        rwa.approve(address(vault), amount);
        uint256 expectedShares = vault.previewDeposit(amount);
        uint256 actualShares   = vault.deposit(amount, alice);
        vm.stopPrank();
        assertEq(actualShares, expectedShares);
    }

    function testFuzz_WithdrawNeverExceedsDeposit(uint256 amount) public {
        amount = bound(amount, 1e9, 100_000e18);
        _mintRWAToAlice(amount);
        vm.startPrank(alice);
        rwa.approve(address(vault), amount);
        vault.deposit(amount, alice);
        uint256 maxOut = vault.maxWithdraw(alice);
        assertLe(maxOut, amount, "alice can withdraw more than she deposited (no yield)");
        vm.stopPrank();
    }

    function testFuzz_DepositWithdrawRoundTrip(uint256 amount) public {
        amount = bound(amount, 1e9, 100_000e18);
        _mintRWAToAlice(amount);
        vm.startPrank(alice);
        rwa.approve(address(vault), amount);
        uint256 shares = vault.deposit(amount, alice);
        uint256 out = vault.redeem(shares, alice, alice);
        vm.stopPrank();
        assertLe(out, amount);
        assertGe(out + 10, amount, "round-trip loss exceeded 10 wei");
    }
}
