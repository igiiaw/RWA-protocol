// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}      from "forge-std/Test.sol";
import {RWAmmPool} from "src/amm/RWAmmPool.sol";
import {IERC20}    from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract AmmHandler is Test {
    RWAmmPool public pool;
    IERC20    public token0;
    IERC20    public token1;

    address[] public actors;
    address   internal currentActor;

    uint256 public ghost_swapsExecuted;
    uint256 public ghost_addLiquidityCalls;
    uint256 public ghost_removeLiquidityCalls;

    modifier useActor(uint256 idx) {
        currentActor = actors[bound(idx, 0, actors.length - 1)];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    constructor(RWAmmPool pool_, address[] memory actors_) {
        pool = pool_;
        token0 = pool_.token0();
        token1 = pool_.token1();
        actors = actors_;
    }

    function swap(uint256 actorIdx, uint256 amountIn, bool zeroForOne) external useActor(actorIdx) {
        (uint112 r0, uint112 r1, ) = pool.getReserves();
        if (r0 == 0 || r1 == 0) return;
        amountIn = bound(amountIn, 1, uint256(zeroForOne ? r0 : r1) / 4);
        IERC20 tokenIn = zeroForOne ? token0 : token1;

        deal(address(tokenIn), currentActor, amountIn * 2);
        tokenIn.approve(address(pool), amountIn);

        try pool.swap(amountIn, 0, address(tokenIn), currentActor, block.timestamp) {
            ghost_swapsExecuted++;
        } catch { /* allow reverts; invariant still holds */ }
    }

    function addLiquidity(uint256 actorIdx, uint256 amount0, uint256 amount1) external useActor(actorIdx) {
        amount0 = bound(amount0, 1e15, 1e22);
        amount1 = bound(amount1, 1e15, 1e22);
        deal(address(token0), currentActor, amount0 * 2);
        deal(address(token1), currentActor, amount1 * 2);
        token0.approve(address(pool), amount0);
        token1.approve(address(pool), amount1);
        try pool.addLiquidity(amount0, amount1, 0, 0, currentActor, block.timestamp) {
            ghost_addLiquidityCalls++;
        } catch {}
    }

    function removeLiquidity(uint256 actorIdx, uint256 lpFrac) external useActor(actorIdx) {
        uint256 lpBal = pool.balanceOf(currentActor);
        if (lpBal == 0) return;
        uint256 lpToBurn = bound(lpFrac, 1, lpBal);
        try pool.removeLiquidity(lpToBurn, 0, 0, currentActor, block.timestamp) {
            ghost_removeLiquidityCalls++;
        } catch {}
    }
}
