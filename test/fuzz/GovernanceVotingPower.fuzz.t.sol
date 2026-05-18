// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest} from "../helpers/BaseTest.sol";

contract GovernanceVotingPower_Fuzz is BaseTest {
    function setUp() public { _deployCore(); }

    function testFuzz_VotingPowerEqualsDelegatedBalance(uint256 amount) public {
        amount = bound(amount, 1e18, 50_000_000e18);
        _grantVotingPower(alice, amount);
        vm.roll(block.number + 1);
        assertEq(gov.getVotes(alice), amount);
    }

    function testFuzz_DelegationTransfersVotingPower(uint256 amount) public {
        amount = bound(amount, 1e18, 50_000_000e18);
        _mintGovTo(alice, amount);
        vm.prank(alice); gov.delegate(bob);
        vm.roll(block.number + 1);
        assertEq(gov.getVotes(bob),   amount);
        assertEq(gov.getVotes(alice), 0);
    }

    function testFuzz_PastVotesSnapshotConsistent(uint256 amount, uint8 blocksAdvance) public {
        amount = bound(amount, 1e18, 50_000_000e18);
        // FIX: bound to >=1 and roll BEFORE sampling snap, so timepoint is
        // strictly less than clock() (ERC-5805 requires past lookups only).
        uint256 advance = bound(uint256(blocksAdvance), 1, 100);

        _grantVotingPower(alice, amount);
        vm.roll(block.number + advance);

        // snap = clock() - 1 is guaranteed past, and (since advance >= 1) is
        // at or after the delegation block, so the lookup returns `amount`.
        uint256 snap = block.number - 1;
        assertEq(gov.getPastVotes(alice, snap), amount);
    }
}
