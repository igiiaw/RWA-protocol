// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}        from "../helpers/BaseTest.sol";
import {IssuerLicenseNFT} from "src/tokens/IssuerLicenseNFT.sol";
import {IAccessControl}  from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IERC721Errors}   from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

contract IssuerLicenseNFT_Unit is BaseTest {
    function setUp() public { _deployCore(); }

    // BaseTest setUp already issued tokenId=1 to issuer1, expiry = block.timestamp + 365 days

    // ----- Issue -----
    function test_IssueLicense_Success() public {
        // Issue a fresh license to issuer2 (issuer1 was claimed in setUp)
        vm.prank(address(timelock));
        uint256 tokenId = license.issueLicense(issuer2, "EU-DE", uint64(block.timestamp + 30 days));
        assertEq(tokenId, 2, "second tokenId should be 2");
        assertEq(license.ownerOf(tokenId), issuer2);
        assertEq(license.issuerToTokenId(issuer2), tokenId);
        assertTrue(license.isActiveIssuer(issuer2));
    }

    function test_IssueLicense_RevertWhenAlreadyIssued() public {
        vm.expectRevert(abi.encodeWithSelector(
            IssuerLicenseNFT.LicenseAlreadyIssued.selector, issuer1
        ));
        vm.prank(address(timelock));
        license.issueLicense(issuer1, "US-NY", uint64(block.timestamp + 1 days));
    }

    function test_IssueLicense_RevertOnPastExpiry() public {
        uint64 pastExpiry = uint64(block.timestamp - 1);
        vm.expectRevert(abi.encodeWithSelector(
            IssuerLicenseNFT.InvalidExpiry.selector, pastExpiry, block.timestamp
        ));
        vm.prank(address(timelock));
        license.issueLicense(issuer2, "US-NY", pastExpiry);
    }

    function test_IssueLicense_RevertOnZeroIssuer() public {
        vm.expectRevert(IssuerLicenseNFT.ZeroAddress.selector);
        vm.prank(address(timelock));
        license.issueLicense(address(0), "US-NY", uint64(block.timestamp + 1 days));
    }

    function test_IssueLicense_RevertWhenNotManager() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, license.LICENSE_MANAGER_ROLE()
        ));
        vm.prank(attacker);
        license.issueLicense(issuer2, "US-NY", uint64(block.timestamp + 1 days));
    }

    // ----- Revoke -----
    function test_RevokeLicense_BurnsAndClearsMapping() public {
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.prank(address(timelock));
        license.revokeLicense(tokenId, "compliance violation");

        // After burn: ownerOf reverts on non-existent token
        vm.expectRevert(abi.encodeWithSelector(
            IERC721Errors.ERC721NonexistentToken.selector, tokenId
        ));
        license.ownerOf(tokenId);

        assertEq(license.issuerToTokenId(issuer1), 0);
        assertFalse(license.isActiveIssuer(issuer1));
    }

    function test_RevokeLicense_RevertWhenNotManager() public {
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, license.LICENSE_MANAGER_ROLE()
        ));
        vm.prank(attacker);
        license.revokeLicense(tokenId, "should fail");
    }

    // ----- Soulbound -----
    function test_Soulbound_RevertOnTransfer() public {
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.expectRevert(IssuerLicenseNFT.SoulboundNonTransferable.selector);
        vm.prank(issuer1);
        license.transferFrom(issuer1, issuer2, tokenId);
    }

    function test_Soulbound_RevertOnSafeTransfer() public {
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.expectRevert(IssuerLicenseNFT.SoulboundNonTransferable.selector);
        vm.prank(issuer1);
        license.safeTransferFrom(issuer1, issuer2, tokenId);
    }

    function test_Soulbound_AllowsBurn() public {
        // The holder can self-burn via ERC721Burnable
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.prank(issuer1);
        license.burn(tokenId);

        vm.expectRevert(abi.encodeWithSelector(
            IERC721Errors.ERC721NonexistentToken.selector, tokenId
        ));
        license.ownerOf(tokenId);
        // Note: self-burn doesn't clear issuerToTokenId (only revokeLicense does);
        // isActiveIssuer still returns true until expiry. This is by design —
        // governance retains the canonical lifecycle channel via revokeLicense.
    }

    // ----- isActiveIssuer -----
    function test_IsActiveIssuer_FalseWhenNoLicense() public view {
        assertFalse(license.isActiveIssuer(bob));
    }

    function test_IsActiveIssuer_FalseAfterExpiry() public {
        vm.warp(block.timestamp + 366 days); // license issued for +365 days in setUp
        assertFalse(license.isActiveIssuer(issuer1));
    }

    function test_IsActiveIssuer_FalseAfterRevoke() public {
        uint256 tokenId = license.issuerToTokenId(issuer1);
        vm.prank(address(timelock));
        license.revokeLicense(tokenId, "test");
        assertFalse(license.isActiveIssuer(issuer1));
    }
}
