// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}       from "../helpers/BaseTest.sol";
import {RWAToken}       from "src/tokens/RWAToken.sol";
import {RWATokenV2}     from "src/tokens/RWATokenV2.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

/// @notice Exercises the full UUPS V1 -> V2 upgrade path:
///         deploy V1 proxy -> mint under V1 -> upgrade implementation to V2
///         -> initializeV2 -> verify pre-upgrade state survived (storage layout
///         is intact) -> exercise the new freeze functionality.
contract RWATokenV2_Upgrade is BaseTest {
    RWATokenV2 internal v2Impl;

    function setUp() public {
        _deployCore();
        // Mint under V1 so we can prove balances survive the upgrade
        _mintRWAToAlice(1_000e18);
        v2Impl = new RWATokenV2();
    }

    function _upgradeToV2() internal {
        // UPGRADER_ROLE is held by the Timelock (set in BaseTest)
        bytes memory initV2 = abi.encodeCall(RWATokenV2.initializeV2, (address(timelock)));
        vm.prank(address(timelock));
        rwa.upgradeToAndCall(address(v2Impl), initV2);
    }

    // ----- Upgrade authorization -----
    function test_Upgrade_RevertWhenNotUpgrader() public {
        bytes memory initV2 = abi.encodeCall(RWATokenV2.initializeV2, (address(timelock)));
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.UPGRADER_ROLE()
        ));
        vm.prank(attacker);
        rwa.upgradeToAndCall(address(v2Impl), initV2);
    }

    function test_Upgrade_Succeeds() public {
        _upgradeToV2();
        // The proxy address is unchanged; it now behaves as a V2
        RWATokenV2 upgraded = RWATokenV2(address(rwa));
        assertTrue(upgraded.hasRole(upgraded.FREEZER_ROLE(), address(timelock)));
    }

    // ----- Storage survival (the core UUPS correctness property) -----
    function test_Upgrade_PreservesState() public {
        // Snapshot pre-upgrade V1 state
        uint256 supplyBefore  = rwa.totalSupply();
        uint256 aliceBefore   = rwa.balanceOf(alice);
        string memory nameBefore = rwa.name();

        _upgradeToV2();

        RWATokenV2 upgraded = RWATokenV2(address(rwa));
        // ERC-7201 namespacing means V1 storage is untouched by the V2 upgrade
        assertEq(upgraded.totalSupply(),     supplyBefore);
        assertEq(upgraded.balanceOf(alice),  aliceBefore);
        assertEq(upgraded.name(),            nameBefore);
        // V1 roles still intact
        assertTrue(upgraded.hasRole(upgraded.MINTER_ROLE(), issuer1));
    }

    function test_Upgrade_RevertOnDoubleInitializeV2() public {
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));
        // reinitializer(2) can only run once
        vm.expectRevert();
        upgraded.initializeV2(address(timelock));
    }

    // ----- Freeze functionality (new in V2) -----
    function test_V2_SetFrozen_BlocksTransferFrom() public {
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));

        vm.prank(address(timelock));
        upgraded.setFrozen(alice, true);
        assertTrue(upgraded.isFrozen(alice));

        vm.expectRevert(abi.encodeWithSelector(
            RWATokenV2.AccountFrozen.selector, alice
        ));
        vm.prank(alice);
        upgraded.transfer(bob, 1e18);
    }

    function test_V2_SetFrozen_BlocksTransferTo() public {
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));

        vm.prank(address(timelock));
        upgraded.setFrozen(bob, true);

        vm.expectRevert(abi.encodeWithSelector(
            RWATokenV2.AccountFrozen.selector, bob
        ));
        vm.prank(alice);
        upgraded.transfer(bob, 1e18);
    }

    function test_V2_Unfreeze_RestoresTransfer() public {
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));

        vm.prank(address(timelock));
        upgraded.setFrozen(alice, true);
        vm.prank(address(timelock));
        upgraded.setFrozen(alice, false);

        assertFalse(upgraded.isFrozen(alice));
        vm.prank(alice);
        upgraded.transfer(bob, 1e18);
        assertEq(upgraded.balanceOf(bob), 1e18);
    }

    function test_V2_SetFrozen_RevertWhenNotFreezer() public {
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));

        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, upgraded.FREEZER_ROLE()
        ));
        vm.prank(attacker);
        upgraded.setFrozen(alice, true);
    }

    function test_V2_FrozenAccount_CanStillBeBurned() public {
        // Governance can still seize funds from a frozen account via burnFrom
        _upgradeToV2();
        RWATokenV2 upgraded = RWATokenV2(address(rwa));

        vm.prank(address(timelock));
        upgraded.setFrozen(alice, true);

        // alice approves the timelock, timelock burns (mint/burn bypass the freeze)
        vm.prank(alice);
        upgraded.approve(address(timelock), 500e18);
        vm.prank(address(timelock));
        upgraded.burnFrom(alice, 500e18);

        assertEq(upgraded.balanceOf(alice), 500e18);
    }

    function test_V2_InitializeV2_SkipsRoleGrantOnZeroFreezer() public {
        // Upgrade with a zero freezer address — no FREEZER_ROLE granted
        bytes memory initV2 = abi.encodeCall(RWATokenV2.initializeV2, (address(0)));
        vm.prank(address(timelock));
        rwa.upgradeToAndCall(address(v2Impl), initV2);

        RWATokenV2 upgraded = RWATokenV2(address(rwa));
        assertFalse(upgraded.hasRole(upgraded.FREEZER_ROLE(), address(0)));
        assertFalse(upgraded.hasRole(upgraded.FREEZER_ROLE(), address(timelock)));
    }
}
