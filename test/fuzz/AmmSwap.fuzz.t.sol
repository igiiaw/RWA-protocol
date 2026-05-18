// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest} from "../helpers/BaseTest.sol";
import {IERC20}   from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract AmmSwap_Fuzz is BaseTest {
    function setUp() public {
        _deployCore();
        // Seed the pool with 100k RWA / 100 WETH
        _mintRWAToAlice(100_000e18);
        weth.mint(alice, 100e18);
        vm.startPrank(alice);
        rwa.approve(address(pool), type(uint256).max);
        weth.approve(address(pool), type(uint256).max);
        pool.addLiquidity(100_000e18, 100e18, 0, 0, alice, block.timestamp);
        vm.stopPrank();
    }

    /// @dev K must never decrease on a successful swap.
    function testFuzz_SwapPreservesKMonotonic(uint256 amountIn, bool zeroForOne) public {
        amountIn = bound(amountIn, 1e15, 10e18);
        (uint112 r0Pre, uint112 r1Pre, ) = pool.getReserves();
        uint256 kPre = uint256(r0Pre) * uint256(r1Pre);

        address tokenIn = zeroForOne ? address(pool.token0()) : address(pool.token1());
        deal(tokenIn, bob, amountIn * 2);
        vm.startPrank(bob);
        IERC20(tokenIn).approve(address(pool), amountIn);
        pool.swap(amountIn, 0, tokenIn, bob, block.timestamp);
        vm.stopPrank();

        (uint112 r0Post, uint112 r1Post, ) = pool.getReserves();
        uint256 kPost = uint256(r0Post) * uint256(r1Post);
        assertGe(kPost, kPre, "K decreased on swap");
    }

    /// @dev getAmountOut output is strictly less than the opposite reserve.
    function testFuzz_GetAmountOutBoundedByReserve(uint256 amountIn) public view {
        amountIn = bound(amountIn, 1, 1e30);
        (uint112 r0, uint112 r1, ) = pool.getReserves();
        uint256 out = pool.getAmountOut(amountIn, r0, r1);
        assertLt(out, r1);
    }

    /// @dev Round-trip swap loses value (fee paid both ways).
    function testFuzz_RoundTripSwapLoses(uint256 amountIn) public {
        amountIn = bound(amountIn, 1e16, 5e18);
        deal(address(weth), bob, amountIn * 2);
        uint256 wethBefore = weth.balanceOf(bob);
        vm.startPrank(bob);
        weth.approve(address(pool), type(uint256).max);
        rwa.approve(address(pool), type(uint256).max);
        pool.swap(amountIn, 0, address(weth), bob, block.timestamp);
        uint256 rwaOut = rwa.balanceOf(bob);
        pool.swap(rwaOut, 0, address(rwa), bob, block.timestamp);
        vm.stopPrank();
        assertLt(weth.balanceOf(bob), wethBefore, "round-trip should lose to fees");
    }

    /// @dev Output is non-zero for reasonable inputs.
    function testFuzz_GetAmountOutNotZeroForReasonableInputs(uint256 amountIn) public view {
        amountIn = bound(amountIn, 1e6, 50e18);
        (uint112 r0, uint112 r1, ) = pool.getReserves();
        assertGt(pool.getAmountOut(amountIn, r0, r1), 0);
    }
}
