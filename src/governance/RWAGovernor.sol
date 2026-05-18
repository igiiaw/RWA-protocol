// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Governor}                        from "@openzeppelin/contracts/governance/Governor.sol";
import {GovernorSettings}                from "@openzeppelin/contracts/governance/extensions/GovernorSettings.sol";
import {GovernorCountingSimple}          from "@openzeppelin/contracts/governance/extensions/GovernorCountingSimple.sol";
import {GovernorVotes}                   from "@openzeppelin/contracts/governance/extensions/GovernorVotes.sol";
import {GovernorVotesQuorumFraction}     from "@openzeppelin/contracts/governance/extensions/GovernorVotesQuorumFraction.sol";
import {GovernorTimelockControl}         from "@openzeppelin/contracts/governance/extensions/GovernorTimelockControl.sol";
import {IVotes}                          from "@openzeppelin/contracts/governance/utils/IVotes.sol";
import {TimelockController}              from "@openzeppelin/contracts/governance/TimelockController.sol";

/// @title  RWAGovernor
/// @notice OpenZeppelin Governor configured for the RWA protocol.
///         Voting delay: ~1 day, period: ~1 week, threshold: 1%, quorum: 4%.
contract RWAGovernor is
    Governor,
    GovernorSettings,
    GovernorCountingSimple,
    GovernorVotes,
    GovernorVotesQuorumFraction,
    GovernorTimelockControl
{
    uint256 public constant PROPOSAL_THRESHOLD_BPS = 100; // 1%
    uint256 public constant BPS_DENOMINATOR        = 10_000;

    constructor(IVotes token_, TimelockController timelock_)
        Governor("RWA Governor")
        GovernorSettings(
            7_200,    // ~1 day at 12s/block (mainnet); adjust per-chain in deploy script if needed
            50_400,   // ~1 week
            0         // overridden below
        )
        GovernorVotes(token_)
        GovernorVotesQuorumFraction(4)
        GovernorTimelockControl(timelock_)
    {}

    function proposalThreshold()
        public
        view
        override(Governor, GovernorSettings)
        returns (uint256)
    {
        uint256 supplyAtCheckpoint = token().getPastTotalSupply(clock() - 1);
        return (supplyAtCheckpoint * PROPOSAL_THRESHOLD_BPS) / BPS_DENOMINATOR;
    }

    function votingDelay()
        public view override(Governor, GovernorSettings) returns (uint256)
    { return super.votingDelay(); }

    function votingPeriod()
        public view override(Governor, GovernorSettings) returns (uint256)
    { return super.votingPeriod(); }

    function quorum(uint256 blockNumber)
        public view override(Governor, GovernorVotesQuorumFraction) returns (uint256)
    { return super.quorum(blockNumber); }

    function state(uint256 proposalId)
        public view override(Governor, GovernorTimelockControl)
        returns (ProposalState)
    { return super.state(proposalId); }

    function proposalNeedsQueuing(uint256 proposalId)
        public view override(Governor, GovernorTimelockControl) returns (bool)
    { return super.proposalNeedsQueuing(proposalId); }

    function _queueOperations(
        uint256 proposalId,
        address[] memory targets,
        uint256[] memory values,
        bytes[]   memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) returns (uint48) {
        return super._queueOperations(proposalId, targets, values, calldatas, descriptionHash);
    }

    function _executeOperations(
        uint256 proposalId,
        address[] memory targets,
        uint256[] memory values,
        bytes[]   memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) {
        super._executeOperations(proposalId, targets, values, calldatas, descriptionHash);
    }

    function _cancel(
        address[] memory targets,
        uint256[] memory values,
        bytes[]   memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) returns (uint256) {
        return super._cancel(targets, values, calldatas, descriptionHash);
    }

    function _executor()
        internal view override(Governor, GovernorTimelockControl) returns (address)
    { return super._executor(); }
}
