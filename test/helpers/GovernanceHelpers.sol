// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}        from "forge-std/Test.sol";
import {RWAGovernor} from "src/governance/RWAGovernor.sol";
import {IGovernor}   from "@openzeppelin/contracts/governance/IGovernor.sol";

abstract contract GovernanceHelpers is Test {
    function _propose(
        RWAGovernor governor,
        address proposer,
        address target,
        bytes memory callData,
        string memory description
    ) internal returns (uint256 id) {
        address[] memory targets   = new address[](1);
        uint256[] memory values    = new uint256[](1);
        bytes[]   memory calldatas = new bytes[](1);
        targets[0]   = target;
        values[0]    = 0;
        calldatas[0] = callData;
        vm.prank(proposer);
        id = governor.propose(targets, values, calldatas, description);
    }

    function _voteToSuccess(
        RWAGovernor governor,
        uint256 id,
        address[] memory voters
    ) internal {
        vm.roll(block.number + governor.votingDelay() + 1);
        for (uint256 i; i < voters.length; ++i) {
            vm.prank(voters[i]);
            governor.castVote(id, 1);
        }
        vm.roll(block.number + governor.votingPeriod() + 1);
    }

    function _queueAndExecute(
        RWAGovernor governor,
        address target,
        bytes memory callData,
        string memory description
    ) internal {
        address[] memory targets   = new address[](1);
        uint256[] memory values    = new uint256[](1);
        bytes[]   memory calldatas = new bytes[](1);
        targets[0]   = target;
        values[0]    = 0;
        calldatas[0] = callData;
        bytes32 descHash = keccak256(bytes(description));
        governor.queue(targets, values, calldatas, descHash);
        vm.warp(block.timestamp + 2 days + 1);
        governor.execute(targets, values, calldatas, descHash);
    }
}
