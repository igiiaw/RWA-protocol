// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}        from "../helpers/BaseTest.sol";
import {TreasuryHandler} from "./handlers/TreasuryHandler.sol";

contract Treasury_Invariant is BaseTest{
    TreasuryHandler internal handler;
    uint256 internal initialTreasuryBalance;

    function setUp() public {
        _deployCore();
        vm.prank(deployer);
        gov.transfer(address(timelock), INITIAL_GOV_SUPPLY - 1_000_000e18);
        initialTreasuryBalance = gov.balanceOf(address(timelock));
        handler = new TreasuryHandler(gov, address(timelock), bob);
        targetContract(address(handler));
    }

    /// @dev Invariant #6: treasury balance == initialBalance + Σ inflows − Σ outflows.
    function invariant_TreasuryAccountingHolds() public view {
        uint256 expected = initialTreasuryBalance
            + handler.ghost_inflows()
            - handler.ghost_outflows();
        assertEq(gov.balanceOf(address(timelock)), expected);
    }
}
