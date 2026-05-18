// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}        from "forge-std/Test.sol";
import {PriceOracle} from "src/oracle/PriceOracle.sol";
import {MockERC20}   from "../mocks/MockERC20.sol";

contract MainnetChainlinkEthUsd_Fork is Test {
    address constant ETH_USD = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpc).length == 0) { vm.skip(true); return; }
        vm.createSelectFork(rpc);
    }

    function test_OracleAdapter_ReadsLiveEthUsdAt18Decimals() public {
        address admin = makeAddr("admin");
        // No sequencer feed on L1
        PriceOracle oracle = new PriceOracle(admin, address(0));
        MockERC20 token = new MockERC20("ETH-proxy", "ETH", 18);
        vm.prank(admin);
        oracle.setFeed(address(token), ETH_USD, 0);

        uint256 priceE18 = oracle.getPrice(address(token));
        // Sanity: ETH/USD between $100 and $100,000
        assertGt(priceE18, 100e18);
        assertLt(priceE18, 100_000e18);
    }
}
