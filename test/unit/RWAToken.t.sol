// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}       from "../helpers/BaseTest.sol";
import {RWAToken}       from "src/tokens/RWAToken.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {ERC1967Proxy}   from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract RWAToken_Unit is BaseTest {
    function setUp() public { _deployCore(); }

    // ----- Initialization -----
    function test_Initialize_StateSetCorrectly() public view {
        assertEq(rwa.name(),   "RWA Gold");
        assertEq(rwa.symbol(), "rwaGOLD");
        assertEq(rwa.porFeed(),       address(porFeed));
        assertEq(rwa.issuerLicense(), address(license));
        assertEq(rwa.maxStaleness(),  DEFAULT_STALE);
        assertTrue(rwa.hasRole(rwa.DEFAULT_ADMIN_ROLE(), address(timelock)));
        assertTrue(rwa.hasRole(rwa.MINTER_ROLE(), issuer1));
    }

    function test_Initialize_RevertOnDoubleInit() public {
        vm.expectRevert();
        rwa.initialize(
            "x", "x",
            address(timelock), issuer1, address(timelock), address(timelock),
            address(porFeed), address(license), DEFAULT_STALE
        );
    }

    function test_Initialize_RevertOnZeroAdmin() public {
        RWAToken impl = new RWAToken();
        bytes memory initData = abi.encodeCall(
            RWAToken.initialize,
            ("x","x", address(0), issuer1, address(timelock), address(timelock),
             address(porFeed), address(license), DEFAULT_STALE)
        );
        vm.expectRevert(RWAToken.ZeroAddress.selector);
        new ERC1967Proxy(address(impl), initData);
    }

    function test_Initialize_RevertOnStalenessTooLong() public {
        RWAToken impl = new RWAToken();
        bytes memory initData = abi.encodeCall(
            RWAToken.initialize,
            ("x","x", address(timelock), issuer1, address(timelock), address(timelock),
             address(porFeed), address(license), 2 days)
        );
        vm.expectRevert(abi.encodeWithSelector(
            RWAToken.StalenessOutOfRange.selector, 2 days, 1 days
        ));
        new ERC1967Proxy(address(impl), initData);
    }

    // ----- Mint -----
    function test_Mint_Success() public {
        vm.prank(issuer1);
        rwa.mint(alice, 1_000e18);
        assertEq(rwa.balanceOf(alice), 1_000e18);
        assertEq(rwa.totalSupply(),    1_000e18);
    }

    function test_Mint_RevertWhenNotMinter() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, rwa.MINTER_ROLE()
        ));
        vm.prank(attacker);
        rwa.mint(alice, 1e18);
    }

    function test_Mint_RevertWhenLicenseRevoked() public {
        // FIX: resolve the tokenId via a view call BEFORE the prank, so the
        // prank applies to revokeLicense, not to issuerToTokenId.
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.prank(address(timelock));
        license.revokeLicense(tokenId, "test revoke");
        vm.expectRevert(abi.encodeWithSelector(
            RWAToken.NotLicensedIssuer.selector, issuer1
        ));
        vm.prank(issuer1);
        rwa.mint(alice, 1e18);
    }

    function test_Mint_RevertWhenLicenseExpired() public {
        vm.warp(block.timestamp + 366 days);
        porFeed.setAnswer(int256(POR_INITIAL));
        vm.expectRevert(abi.encodeWithSelector(
            RWAToken.NotLicensedIssuer.selector, issuer1
        ));
        vm.prank(issuer1);
        rwa.mint(alice, 1e18);
    }

    function test_Mint_RevertWhenPoRStale() public {
        porFeed.setStaleness(DEFAULT_STALE + 1);
        vm.expectRevert();
        vm.prank(issuer1);
        rwa.mint(alice, 1e18);
    }

    function test_Mint_RevertWhenPoRStaleRound() public {
        porFeed.setStaleRound();
        vm.expectRevert();
        vm.prank(issuer1);
        rwa.mint(alice, 1e18);
    }

    function test_Mint_RevertWhenInsufficientReserves() public {
        vm.expectRevert();
        vm.prank(issuer1);
        rwa.mint(alice, POR_INITIAL + 1);
    }

    function test_Mint_RevertOnZeroAmount() public {
        vm.expectRevert(RWAToken.ZeroAmount.selector);
        vm.prank(issuer1);
        rwa.mint(alice, 0);
    }

    function test_Mint_RevertOnZeroRecipient() public {
        vm.expectRevert(RWAToken.ZeroAddress.selector);
        vm.prank(issuer1);
        rwa.mint(address(0), 1e18);
    }

    // ----- Burn -----
    function test_Burn_Success() public {
        _mintRWAToAlice(1_000e18);
        vm.prank(alice);
        rwa.burn(400e18);
        assertEq(rwa.balanceOf(alice), 600e18);
    }

    function test_BurnFrom_RespectsAllowance() public {
        _mintRWAToAlice(1_000e18);
        vm.prank(alice);
        rwa.approve(bob, 500e18);
        vm.prank(bob);
        rwa.burnFrom(alice, 500e18);
        assertEq(rwa.balanceOf(alice), 500e18);
        assertEq(rwa.allowance(alice, bob), 0);
    }

    // ----- Pause -----
    function test_Pause_BlocksTransfers() public {
        _mintRWAToAlice(1_000e18);
        vm.prank(address(timelock));
        rwa.pause();
        vm.expectRevert();
        vm.prank(alice);
        rwa.transfer(bob, 1e18);
    }
}
