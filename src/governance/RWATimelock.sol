// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";

/// @title  RWATimelock
/// @notice 2-day delay timelock. Owns the treasury and all admin roles across the
///         protocol. Proposer is the Governor; executor is open (address(0)).
contract RWATimelock is TimelockController {
    error InvalidMinDelay(uint256 provided, uint256 required);

    uint256 public constant REQUIRED_MIN_DELAY = 2 days;

    constructor(
        uint256 minDelay,
        address[] memory proposers,
        address[] memory executors,
        address admin
    ) TimelockController(minDelay, proposers, executors, admin) {
        if (minDelay < REQUIRED_MIN_DELAY) {
            revert InvalidMinDelay(minDelay, REQUIRED_MIN_DELAY);
        }
    }
}
