// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}         from "../helpers/BaseTest.sol";
import {RWAToken}         from "src/tokens/RWAToken.sol";
import {IAccessControl}   from "@openzeppelin/contracts/access/IAccessControl.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";
import {IssuerLicenseNFT} from "src/tokens/IssuerLicenseNFT.sol";

/// @notice Covers RWAToken admin setters, UUPS authorization, unpause, and
///         view functions that the primary RWAToken.t.sol suite did not reach.
contract RWAToken_AdminAndViews is BaseTest {
    function setUp() public { _deployCore(); }

    // ----- setPoRFeed -----
    function test_SetPoRFeed_Success() public {
        MockAggregatorV3 newFeed = new MockAggregatorV3(8, "New PoR");
        vm.prank(address(timelock));
        rwa.setPoRFeed(address(newFeed));
        assertEq(rwa.porFeed(), address(newFeed));
        assertEq(rwa.porFeedDecimals(), 8);
    }

    function test_SetPoRFeed_RevertOnZero() public {
        vm.expectRevert(RWAToken.ZeroAddress.selector);
        vm.prank(address(timelock));
        rwa.setPoRFeed(address(0));
    }

    function test_SetPoRFeed_RevertWhenNotAdmin() public {
        MockAggregatorV3 newFeed = new MockAggregatorV3(8, "x");
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.DEFAULT_ADMIN_ROLE()
        ));
        vm.prank(attacker);
        rwa.setPoRFeed(address(newFeed));
    }

    // ----- setIssuerLicense -----
    function test_SetIssuerLicense_Success() public {
        IssuerLicenseNFT newLicense = new IssuerLicenseNFT(address(timelock));
        vm.prank(address(timelock));
        rwa.setIssuerLicense(address(newLicense));
        assertEq(rwa.issuerLicense(), address(newLicense));
    }

    function test_SetIssuerLicense_RevertOnZero() public {
        vm.expectRevert(RWAToken.ZeroAddress.selector);
        vm.prank(address(timelock));
        rwa.setIssuerLicense(address(0));
    }

    function test_SetIssuerLicense_RevertWhenNotAdmin() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.DEFAULT_ADMIN_ROLE()
        ));
        vm.prank(attacker);
        rwa.setIssuerLicense(address(license));
    }

    // ----- setMaxStaleness -----
    function test_SetMaxStaleness_Success() public {
        vm.prank(address(timelock));
        rwa.setMaxStaleness(7_200);
        assertEq(rwa.maxStaleness(), 7_200);
    }

    function test_SetMaxStaleness_RevertOnZero() public {
        vm.expectRevert(abi.encodeWithSelector(
            RWAToken.StalenessOutOfRange.selector, uint256(0), uint256(1 days)
        ));
        vm.prank(address(timelock));
        rwa.setMaxStaleness(0);
    }

    function test_SetMaxStaleness_RevertWhenTooLong() public {
        vm.expectRevert(abi.encodeWithSelector(
            RWAToken.StalenessOutOfRange.selector, uint256(2 days), uint256(1 days)
        ));
        vm.prank(address(timelock));
        rwa.setMaxStaleness(2 days);
    }

    function test_SetMaxStaleness_RevertWhenNotAdmin() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.DEFAULT_ADMIN_ROLE()
        ));
        vm.prank(attacker);
        rwa.setMaxStaleness(7_200);
    }

    // ----- pause / unpause -----
    function test_Unpause_RestoresTransfers() public {
        _mintRWAToAlice(1_000e18);
        vm.prank(address(timelock));
        rwa.pause();
        vm.prank(address(timelock));
        rwa.unpause();
        // Transfer now succeeds
        vm.prank(alice);
        rwa.transfer(bob, 1e18);
        assertEq(rwa.balanceOf(bob), 1e18);
    }

    function test_Unpause_RevertWhenNotPauser() public {
        vm.prank(address(timelock));
        rwa.pause();
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.PAUSER_ROLE()
        ));
        vm.prank(attacker);
        rwa.unpause();
    }

    function test_Pause_RevertWhenNotPauser() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.PAUSER_ROLE()
        ));
        vm.prank(attacker);
        rwa.pause();
    }

    // ----- views -----
    function test_View_ReservesScaled() public view {
        // PoR feed answers POR_INITIAL at 18 decimals; token is 18 decimals →
        // scaled reserves equal the raw answer.
        assertEq(rwa.reservesScaled(), POR_INITIAL);
    }

    function test_View_PorFeedDecimals() public view {
        assertEq(rwa.porFeedDecimals(), 18);
    }

    function test_View_MaxStaleness() public view {
        assertEq(rwa.maxStaleness(), DEFAULT_STALE);
    }

    // ----- mint after admin swaps the PoR feed -----
    function test_Mint_UsesUpdatedPoRFeedAfterSwap() public {
        // Install a new feed reporting a *smaller* reserve, then prove the
        // mint cap follows the new feed.
        MockAggregatorV3 smallFeed = new MockAggregatorV3(18, "Small PoR");
        smallFeed.setAnswer(int256(uint256(100e18)));
        vm.prank(address(timelock));
        rwa.setPoRFeed(address(smallFeed));

        // Minting 100e18 is OK; 100e18 + 1 exceeds the new reserve
        vm.prank(issuer1);
        rwa.mint(alice, 100e18);

        vm.expectRevert();
        vm.prank(issuer1);
        rwa.mint(alice, 1);
    }
}
