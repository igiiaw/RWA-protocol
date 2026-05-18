// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}         from "../helpers/BaseTest.sol";
import {RewardDistributor} from "src/vault/RewardDistributor.sol";

contract RewardDistributor_Unit is BaseTest {
    function setUp() public {
        _deployCore();
        _mintRWAToAlice(100_000e18);

        // FIX: read FUNDER_ROLE() to a local BEFORE pranking, so the prank
        // applies to grantRole, not to the view-call argument evaluation.
        bytes32 funderRole = distributor.FUNDER_ROLE();
        vm.prank(address(timelock));
        distributor.grantRole(funderRole, alice);

        vm.prank(alice);
        rwa.approve(address(distributor), type(uint256).max);
    }

    function test_Fund_PullsTokens() public {
        vm.prank(alice);
        distributor.fund(10_000e18);
        assertEq(rwa.balanceOf(address(distributor)), 10_000e18);
        assertEq(distributor.unstreamedReserve(), 10_000e18);
    }

    function test_StartEpoch_SetsRate() public {
        vm.prank(alice);
        distributor.fund(10_000e18);
        vm.prank(address(timelock));
        distributor.startEpoch(10_000e18, 10_000); // 1 RWA / second
        assertEq(distributor.rewardRate(), 1e18);
        assertEq(distributor.rewardDuration(), 10_000);
        assertEq(distributor.periodFinish(), block.timestamp + 10_000);
        assertEq(distributor.unstreamedReserve(), 0);
    }

    function test_StartEpoch_RevertWhenActive() public {
        vm.prank(alice);
        distributor.fund(20_000e18);

        vm.prank(address(timelock));
        distributor.startEpoch(10_000e18, 10_000);

        vm.expectRevert();
        vm.prank(address(timelock));
        distributor.startEpoch(10_000e18, 10_000);
    }

    function test_Drip_TransfersAndNotifies() public {
        vm.prank(alice);
        distributor.fund(10_000e18);
        vm.prank(address(timelock));
        distributor.startEpoch(10_000e18, 10_000);

        vm.warp(block.timestamp + 100);
        uint256 vaultBefore = rwa.balanceOf(address(vault));
        uint256 dripped = distributor.drip();
        assertEq(dripped, 100e18);
        assertEq(rwa.balanceOf(address(vault)), vaultBefore + 100e18);
    }

    function test_Drip_CapsAtPeriodFinish() public {
        vm.prank(alice);
        distributor.fund(10_000e18);
        vm.prank(address(timelock));
        distributor.startEpoch(10_000e18, 10_000);

        vm.warp(block.timestamp + 50_000);
        uint256 dripped = distributor.drip();
        assertEq(dripped, 10_000e18);

        uint256 secondDrip = distributor.drip();
        assertEq(secondDrip, 0);
    }

    function test_Drip_NoopWhenNothingPending() public {
        assertEq(distributor.pendingDrip(), 0);
        uint256 dripped = distributor.drip();
        assertEq(dripped, 0);
    }

    function test_RecoverUnstreamed_RevertWhenExceedsReserve() public {
        vm.prank(alice);
        distributor.fund(1_000e18);

        vm.expectRevert(abi.encodeWithSelector(
            RewardDistributor.InsufficientBalance.selector, 2_000e18, 1_000e18
        ));
        vm.prank(address(timelock));
        distributor.recoverUnstreamed(bob, 2_000e18);
    }
}
