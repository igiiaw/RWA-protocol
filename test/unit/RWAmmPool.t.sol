// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}  from "../helpers/BaseTest.sol";
import {RWAmmPool} from "src/amm/RWAmmPool.sol";
import {IERC20}    from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract RWAmmPool_Unit is BaseTest {
    function setUp() public {
        _deployCore();
        // Pre-fund alice with both tokens for liquidity setup
        _mintRWAToAlice(100_000e18);
        weth.mint(alice, 1_000_000e18);
        vm.startPrank(alice);
        rwa.approve(address(pool),  type(uint256).max);
        weth.approve(address(pool), type(uint256).max);
        vm.stopPrank();
    }

    // ----- addLiquidity -----
    function test_AddLiquidity_FirstDeposit_LocksMinimum() public {
        vm.prank(alice);
        (uint256 used0, uint256 used1, uint256 liq) =
            pool.addLiquidity(10_000e18, 10e18, 0, 0, alice, block.timestamp);

        assertEq(used0, 10_000e18);
        assertEq(used1, 10e18);
        assertGt(liq, 0);
        // MINIMUM_LIQUIDITY (1000) locked at dead address
        assertEq(pool.balanceOf(address(0xdead)), pool.MINIMUM_LIQUIDITY());
        assertEq(pool.balanceOf(alice), liq);
    }

    function test_AddLiquidity_SecondDeposit_ProRata() public {
        vm.prank(alice);
        pool.addLiquidity(1_000e18, 1e18, 0, 0, alice, block.timestamp);
        uint256 firstLiq = pool.balanceOf(alice);

        vm.prank(alice);
        (uint256 u0, uint256 u1, uint256 liq) =
            pool.addLiquidity(100e18, 0.1e18, 0, 0, alice, block.timestamp);
        assertEq(u0, 100e18);
        assertEq(u1, 0.1e18);
        assertGt(liq, 0);
        assertApproxEqRel(liq, firstLiq / 10, 0.01e18);
    }

    function test_AddLiquidity_RevertOnDeadlinePast() public {
        uint256 stale = block.timestamp - 1;
        vm.expectRevert(abi.encodeWithSelector(
            RWAmmPool.DeadlineExpired.selector, stale, block.timestamp
        ));
        vm.prank(alice);
        pool.addLiquidity(1e18, 1e18, 0, 0, alice, stale);
    }

    // ----- removeLiquidity helpers -----
    function _expectedRemoveAmounts(uint256 liquidity)
        internal
        view
        returns (uint256 expected0, uint256 expected1)
    {
        (uint112 reserve0, uint112 reserve1,) = pool.getReserves();
        uint256 supply = pool.totalSupply();

        expected0 = (uint256(reserve0) * liquidity) / supply;
        expected1 = (uint256(reserve1) * liquidity) / supply;
    }

    // ----- removeLiquidity -----
    function test_RemoveLiquidity_ReturnsProRata() public {
        uint256 deadline = block.timestamp + 1 hours;
        
        vm.startPrank(alice);
        pool.addLiquidity(1_000e18, 1e18, 0, 0, alice, deadline);
        
        uint256 removeAmount = pool.balanceOf(alice) / 2;
        (uint256 expected0, uint256 expected1) = _expectedRemoveAmounts(removeAmount);
        
        (uint256 a0, uint256 a1) =
            pool.removeLiquidity(removeAmount, 0, 0, alice, deadline);
        vm.stopPrank();
        
        assertApproxEqAbs(a0, expected0, 1);
        assertApproxEqAbs(a1, expected1, 1);
    }

    function test_RemoveLiquidity_RevertOnSlippageA() public {
        vm.startPrank(alice);
        pool.addLiquidity(1_000e18, 1e18, 0, 0, alice, block.timestamp);
        uint256 lpBal = pool.balanceOf(alice);
        vm.expectRevert();
        pool.removeLiquidity(lpBal / 2, type(uint256).max, 0, alice, block.timestamp);
        vm.stopPrank();
    }

    // ----- swap helpers -----
    function _seedPool() internal {
        vm.prank(alice);
        pool.addLiquidity(100_000e18, 100e18, 0, 0, alice, block.timestamp);
    }

    /// @dev Resolve the "other" side of the pair as an IERC20, independent of
    ///      which token is token0/token1 (canonical sort is by address).
    function _otherToken(address tokenIn) internal view returns (IERC20) {
        return tokenIn == address(rwa) ? IERC20(address(weth)) : IERC20(address(rwa));
    }

    function test_Swap_Token0ForToken1() public {
        _seedPool();
        address t0 = address(pool.token0());
        deal(t0, bob, 1_000_000e18);
        vm.startPrank(bob);
        IERC20(t0).approve(address(pool), 2e18);
        IERC20 tokenOut = _otherToken(t0);
        uint256 outBefore = tokenOut.balanceOf(bob);
        pool.swap(1e18, 0, t0, bob, block.timestamp);
        uint256 outAfter  = tokenOut.balanceOf(bob);
        vm.stopPrank();
        assertGt(outAfter, outBefore);
    }

    function test_Swap_Token1ForToken0() public {
        _seedPool();
        address t1 = address(pool.token1());
        deal(t1, bob, 1_000_000e18);
        vm.startPrank(bob);
        IERC20(t1).approve(address(pool), 1e18);
        IERC20 tokenOut = _otherToken(t1);
        uint256 outBefore = tokenOut.balanceOf(bob);
        pool.swap(1e18, 0, t1, bob, block.timestamp);
        uint256 outAfter  = tokenOut.balanceOf(bob);
        vm.stopPrank();
        assertGt(outAfter, outBefore);
    }

    function test_Swap_RevertOnSlippage() public {
        _seedPool();
        deal(address(weth), bob, 1_000_000e18);
        vm.startPrank(bob);
        weth.approve(address(pool), 1e18);
        vm.expectRevert(RWAmmPool.InsufficientOutputAmount.selector);
        pool.swap(1e18, type(uint256).max, address(weth), bob, block.timestamp);
        vm.stopPrank();
    }

    function test_Swap_RevertOnInvalidTokenIn() public {
        _seedPool();
        vm.expectRevert(abi.encodeWithSelector(
            RWAmmPool.InvalidTokenIn.selector, address(0xBEEF)
        ));
        vm.prank(bob);
        pool.swap(1e18, 0, address(0xBEEF), bob, block.timestamp);
    }

    function test_Swap_RevertOnRecipientIsPoolToken() public {
        _seedPool();
        deal(address(weth), bob, 1_000_000e18);
        vm.startPrank(bob);
        weth.approve(address(pool), 1e18);
        vm.expectRevert(RWAmmPool.InvalidRecipient.selector);
        pool.swap(1e18, 0, address(weth), address(rwa), block.timestamp);
        vm.stopPrank();
    }

    // ----- sync / skim -----
    function test_Sync_RealignsReserves() public {
        _seedPool();
        deal(address(weth), address(pool), weth.balanceOf(address(pool)) + 5e18);
        (uint112 r0Pre, uint112 r1Pre, ) = pool.getReserves();
        pool.sync();
        (uint112 r0Post, uint112 r1Post, ) = pool.getReserves();
        if (address(pool.token0()) == address(weth)) {
            assertEq(r0Post, r0Pre + 5e18);
            assertEq(r1Post, r1Pre);
        } else {
            assertEq(r1Post, r1Pre + 5e18);
            assertEq(r0Post, r0Pre);
        }
    }

    function test_Skim_TransfersExcess() public {
        _seedPool();
        deal(address(weth), address(pool), weth.balanceOf(address(pool)) + 5e18);
        uint256 bobBefore = weth.balanceOf(bob);
        pool.skim(bob);
        assertEq(weth.balanceOf(bob), bobBefore + 5e18);
    }
}