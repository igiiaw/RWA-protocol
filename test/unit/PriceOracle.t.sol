// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}         from "../helpers/BaseTest.sol";
import {PriceOracle}      from "src/oracle/PriceOracle.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";
import {MockERC20}        from "../mocks/MockERC20.sol";
import {MockUSDC}         from "../mocks/MockUSDC.sol";

contract PriceOracle_Unit is BaseTest {
    MockERC20         internal token18;
    MockUSDC          internal token6;
    MockAggregatorV3  internal feed18;
    MockAggregatorV3  internal feed8;
    MockAggregatorV3  internal feed24; // unusually-large feed for the downscale test

    function setUp() public {
        _deployCore();
        token18 = new MockERC20("Test18", "T18", 18);
        token6  = new MockUSDC();
        feed18  = new MockAggregatorV3(18, "T18/USD");
        feed8   = new MockAggregatorV3(8,  "T6/USD");
        feed24  = new MockAggregatorV3(24, "Big/USD");
        // Set initial fresh answers
        feed18.setAnswer(2_000e18); // $2000 normalised
        feed8.setAnswer(int256(1e8));     // $1 at 8 decimals
        feed24.setAnswer(int256(5 * 1e24)); // $5 at 24 decimals
    }

    // ----- Happy path -----
    function test_GetPrice_Success_18DecFeed() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        assertEq(oracle.getPrice(address(token18)), 2_000e18);
    }

    function test_GetPrice_Normalizes_8DecFeed_To18() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token6), address(feed8), 0);
        // feed answer = 1e8 at 8 decimals → expected 1e18 at 18 decimals
        assertEq(oracle.getPrice(address(token6)), 1e18);
    }

    function test_GetPrice_Normalizes_24DecFeed_To18() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed24), 0);
        // answer = 5e24 at 24 decimals → expected 5e18 at 18 decimals (downscale)
        assertEq(oracle.getPrice(address(token18)), 5e18);
    }

    // ----- Reverts -----
    function test_GetPrice_RevertOnUnconfigured() public {
        vm.expectRevert(abi.encodeWithSelector(
            PriceOracle.TokenNotConfigured.selector, address(token18)
        ));
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_RevertOnStale() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 600); // 10-min freshness
        feed18.setStaleness(601);
        vm.expectRevert(); // PriceStale dynamic args
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_RevertOnStaleRound() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        feed18.setStaleRound();
        vm.expectRevert();
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_RevertOnIncompleteRound() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        feed18.setIncomplete();
        vm.expectRevert(PriceOracle.PriceIncompleteRound.selector);
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_RevertOnNonPositive() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        feed18.setAnswer(0);
        vm.expectRevert(abi.encodeWithSelector(
            PriceOracle.PriceNonPositive.selector, int256(0)
        ));
        oracle.getPrice(address(token18));
    }

    // ----- Sequencer -----
    function test_GetPrice_RevertWhenSequencerDown() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        // Flip the sequencer to "down" (answer = 1)
        seqFeed.setUp(false);
        vm.warp(block.timestamp + 3601); // past grace, but down
        vm.expectRevert(PriceOracle.SequencerDown.selector);
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_RevertWhenSequencerInGrace() public {
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        // Reset to "just came up" — startedAt = now
        seqFeed.setUp(true);
        vm.expectRevert(); // SequencerGracePeriod dynamic args
        oracle.getPrice(address(token18));
    }

    function test_GetPrice_SequencerCheckSkippedWhenFeedZero() public {
        // Deploy a new oracle with no sequencer feed configured
        PriceOracle plain = new PriceOracle(address(this), address(0));
        plain.setFeed(address(token18), address(feed18), 0);
        // Should succeed despite no sequencer check
        assertEq(plain.getPrice(address(token18)), 2_000e18);
    }

    // ----- getValueE18 -----
    function test_GetValueE18_AccountsForTokenDecimals() public {
        // token18 priced at $2000; 0.5 token = $1000 = 1000e18
        vm.prank(address(timelock));
        oracle.setFeed(address(token18), address(feed18), 0);
        uint256 value = oracle.getValueE18(address(token18), 0.5e18);
        assertEq(value, 1000e18);
    }

    function test_GetValueE18_With6DecToken() public {
        // token6 (USDC) priced at $1 via feed8; 1_000_000 micro-USDC = $1 = 1e18
        vm.prank(address(timelock));
        oracle.setFeed(address(token6), address(feed8), 0);
        uint256 value = oracle.getValueE18(address(token6), 1_000_000);
        assertEq(value, 1e18);
    }
}
