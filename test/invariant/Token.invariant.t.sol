// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {TokenHandler} from "./handlers/TokenHandler.sol";

contract Token_Invariant is BaseTest {
    TokenHandler internal handler;
    address[]    internal holders;

    function setUp() public {
        _deployCore();

        // Seed some balances so the handler has tokens to push around.
        _mintRWAToAlice(100e18);
        vm.prank(issuer1); rwa.mint(bob,   50e18);
        vm.prank(issuer1); rwa.mint(carol, 30e18);

        holders = new address[](6);
        holders[0] = alice;
        holders[1] = bob;
        holders[2] = carol;
        holders[3] = address(pool);
        holders[4] = address(vault);
        holders[5] = address(distributor);

        handler = new TokenHandler(rwa, holders);
        targetContract(address(handler));
    }

    /// @dev Invariant #5: totalSupply >= sum of balances over the seeded holder set.
    ///      Use `<=` because handler-driven transfers may move tokens to addresses
    ///      outside our seeded set; supply-inflation bugs would make sum > supply,
    ///      which is what this invariant catches.
    function invariant_TotalSupplyEqualsKnownBalances() public view {
        uint256 sum;
        for (uint256 i; i < holders.length; ++i) sum += rwa.balanceOf(holders[i]);
        assertLe(sum, rwa.totalSupply());
    }
}
