// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}            from "forge-std/Test.sol";
import {GovernanceToken} from "src/governance/GovernanceToken.sol";

/// @notice Tracks treasury inflows/outflows via simulated governance actions.
contract TreasuryHandler is Test {
    GovernanceToken public gov;
    address public treasury;
    address public actor;

    uint256 public ghost_inflows;
    uint256 public ghost_outflows;

    constructor(GovernanceToken g, address t, address a) {
        gov = g; treasury = t; actor = a;
    }

    function deposit(uint256 amount) external {
        amount = bound(amount, 1e18, 1_000_000e18);
        deal(address(gov), address(this), amount);
        gov.transfer(treasury, amount);
        ghost_inflows += amount;
    }

    function withdraw(uint256 amount) external {
        uint256 bal = gov.balanceOf(treasury);
        if (bal == 0) return;
        amount = bound(amount, 1, bal);
        vm.prank(treasury);
        gov.transfer(actor, amount);
        ghost_outflows += amount;
    }
}
