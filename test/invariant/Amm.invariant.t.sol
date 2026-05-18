// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {AmmHandler}   from "./handlers/AmmHandler.sol";

contract Amm_Invariant is BaseTest{
    AmmHandler internal handler;
    uint256    internal kInitial;

    function setUp() public {
        _deployCore();
        // seed pool
        _mintRWAToAlice(50_000e18);
        weth.mint(alice, 50e18);
        vm.startPrank(alice);
        rwa.approve(address(pool),  type(uint256).max);
        weth.approve(address(pool), type(uint256).max);
        pool.addLiquidity(50_000e18, 50e18, 0, 0, alice, block.timestamp);
        vm.stopPrank();

        (uint112 r0, uint112 r1,) = pool.getReserves();
        kInitial = uint256(r0) * uint256(r1);

        address[] memory actors = new address[](3);
        actors[0] = alice; actors[1] = bob; actors[2] = carol;
        handler = new AmmHandler(pool, actors);

        targetContract(address(handler));
    }

    /// @dev Invariant #1: K never decreases below initial (allowing for adds/removes).
    function invariant_KNeverDecreasesOnSwap() public view {
        if (handler.ghost_removeLiquidityCalls() == 0) {
            (uint112 r0, uint112 r1,) = pool.getReserves();
            assertGe(uint256(r0) * uint256(r1), kInitial);
        }
    }

    /// @dev Invariant #2: LP supply == sum of LP balances.
    function invariant_LpSupplyAccountedFor() public view {
        uint256 sum = pool.balanceOf(address(0xdead));
        sum += pool.balanceOf(alice);
        sum += pool.balanceOf(bob);
        sum += pool.balanceOf(carol);
        sum += pool.balanceOf(address(pool));
        assertEq(sum, pool.totalSupply());
    }
}
