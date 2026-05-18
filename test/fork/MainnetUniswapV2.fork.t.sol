// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}   from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IUniswapV2Router02 {
    function getAmountsOut(uint256 amountIn, address[] calldata path)
        external view returns (uint256[] memory);
}

contract MainnetUniswapV2_Fork is Test {
    address constant ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant WETH   = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant USDC   = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpc).length == 0) { vm.skip(true); return; }
        vm.createSelectFork(rpc);
    }

    function test_GetAmountsOut_ReturnsNonZero() public view {
        address[] memory path = new address[](2);
        path[0] = WETH; path[1] = USDC;
        uint256[] memory outs = IUniswapV2Router02(ROUTER).getAmountsOut(1 ether, path);
        assertGt(outs[1], 0);
    }
}
