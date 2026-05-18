// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC721}         from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721Burnable} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721Burnable.sol";
import {AccessControl}  from "@openzeppelin/contracts/access/AccessControl.sol";
import {IIssuerLicense} from "../interfaces/IIssuerLicense.sol";

/// @title  IssuerLicenseNFT
/// @notice Soulbound ERC-721 representing an authorized issuer's right to mint
///         RWA tokens. Holding this NFT (alongside MINTER_ROLE on RWAToken) is
///         a precondition for minting. Governance can revoke via burn.
/// @dev    Pattern: Role-Based Access Control. Soulbound enforced in `_update`.
contract IssuerLicenseNFT is ERC721, ERC721Burnable, AccessControl, IIssuerLicense {
    bytes32 public constant LICENSE_MANAGER_ROLE = keccak256("LICENSE_MANAGER_ROLE");

    error SoulboundNonTransferable();
    error ZeroAddress();
    error LicenseAlreadyIssued(address issuer);
    error InvalidExpiry(uint64 expiresAt, uint256 nowTs);

    event LicenseIssued(
        address indexed issuer,
        uint256 indexed tokenId,
        string  jurisdiction,
        uint64  expiresAt
    );
    event LicenseRevoked(address indexed issuer, uint256 indexed tokenId, string reason);

    struct License {
        string jurisdiction;
        uint64 expiresAt;   // 0 = no expiry
        uint64 issuedAt;
    }

    uint256 private _nextTokenId = 1;
    mapping(uint256 => License) public licenses;
    mapping(address => uint256) public issuerToTokenId; // 0 = none

    constructor(address admin) ERC721("RWA Issuer License", "RWA-LIC") {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(LICENSE_MANAGER_ROLE, admin);
    }

    /// @notice Issue a new license. One active license per issuer at a time.
    function issueLicense(
        address issuer,
        string calldata jurisdiction,
        uint64  expiresAt
    ) external onlyRole(LICENSE_MANAGER_ROLE) returns (uint256 tokenId) {
        if (issuer == address(0)) revert ZeroAddress();
        if (issuerToTokenId[issuer] != 0) revert LicenseAlreadyIssued(issuer);
        if (expiresAt != 0 && expiresAt <= block.timestamp) {
            revert InvalidExpiry(expiresAt, block.timestamp);
        }

        tokenId = _nextTokenId++;
        licenses[tokenId] = License({
            jurisdiction: jurisdiction,
            expiresAt:    expiresAt,
            issuedAt:     uint64(block.timestamp)
        });
        issuerToTokenId[issuer] = tokenId;

        _safeMint(issuer, tokenId);
        emit LicenseIssued(issuer, tokenId, jurisdiction, expiresAt);
    }

    /// @notice Revoke a license. Burns the NFT and clears the issuer mapping.
    function revokeLicense(uint256 tokenId, string calldata reason)
        external
        onlyRole(LICENSE_MANAGER_ROLE)
    {
        address holder = ownerOf(tokenId);
        delete issuerToTokenId[holder];
        delete licenses[tokenId];
        _burn(tokenId);
        emit LicenseRevoked(holder, tokenId, reason);
    }

    /// @inheritdoc IIssuerLicense
    function isActiveIssuer(address issuer) external view returns (bool) {
        uint256 tokenId = issuerToTokenId[issuer];
        if (tokenId == 0) return false;
        uint64 exp = licenses[tokenId].expiresAt;
        if (exp != 0 && block.timestamp > exp) return false;
        return true;
    }

    /// @dev Soulbound enforcement: allow mint (from=0) and burn (to=0), block transfers.
    function _update(address to, uint256 tokenId, address auth)
        internal
        override
        returns (address from)
    {
        from = _ownerOf(tokenId);
        if (from != address(0) && to != address(0)) revert SoulboundNonTransferable();
        return super._update(to, tokenId, auth);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, AccessControl)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
