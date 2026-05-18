// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}            from "../helpers/BaseTest.sol";
import {GovernanceHelpers}   from "../helpers/GovernanceHelpers.sol";
import {MerkleAirdrop}       from "src/airdrop/MerkleAirdrop.sol";
import {GovernanceToken}     from "src/governance/GovernanceToken.sol";
import {IGovernor}           from "@openzeppelin/contracts/governance/IGovernor.sol";

contract Governance_FullLifecycle is BaseTest, GovernanceHelpers {
    MerkleAirdrop internal airdrop;

    function setUp() public {
        _deployCore();

        airdrop = new MerkleAirdrop(
            gov,
            keccak256("stub-root"),
            uint64(block.timestamp + 180 days),
            address(timelock),
            address(timelock)
        );
        vm.prank(deployer);
        gov.transfer(address(airdrop), 10_000_000e18);

        // Distribute voting power: alice 5%, bob 3%, carol 2%
        _grantVotingPower(alice, 5_000_000e18);
        _grantVotingPower(bob,   3_000_000e18);
        _grantVotingPower(carol, 2_000_000e18);

        vm.roll(block.number + 1);
    }

    function test_FullLifecycle_AirdropSweep() public {
        vm.warp(block.timestamp + 181 days);

        bytes memory call = abi.encodeCall(MerkleAirdrop.sweep, ());
        string memory desc = "Sweep unclaimed airdrop tokens to treasury";
        uint256 id = _propose(governor, alice, address(airdrop), call, desc);
        assertEq(uint256(governor.state(id)), uint256(IGovernor.ProposalState.Pending));

        address[] memory voters = new address[](2);
        voters[0] = alice; voters[1] = bob;
        _voteToSuccess(governor, id, voters);
        assertEq(uint256(governor.state(id)), uint256(IGovernor.ProposalState.Succeeded));

        uint256 treasuryBefore = gov.balanceOf(address(timelock));
        _queueAndExecute(governor, address(airdrop), call, desc);

        assertEq(gov.balanceOf(address(airdrop)), 0);
        assertEq(gov.balanceOf(address(timelock)), treasuryBefore + 10_000_000e18);
    }
}
