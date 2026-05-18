// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20Upgradeable}         from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {PausableUpgradeable}      from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {UUPSUpgradeable}          from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {Initializable}            from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";

import {IProofOfReserveFeed} from "../interfaces/IProofOfReserveFeed.sol";
import {IIssuerLicense}      from "../interfaces/IIssuerLicense.sol";

/// @title  RWAToken
/// @notice ERC-20 asset-backed token. Mint requires (1) MINTER_ROLE,
///         (2) an active Issuer License, (3) a fresh PoR feed,
///         (4) totalSupply + amount <= reserves (decimal-scaled).
/// @dev    Patterns: UUPS Upgradeable, Role-Based Access Control,
///         Checks-Effects-Interactions, Pausable circuit breaker.
/// @custom:storage-location erc7201:rwa.storage.RWAToken
contract RWAToken is
    Initializable,
    ERC20Upgradeable,
    AccessControlUpgradeable,
    PausableUpgradeable,
    UUPSUpgradeable
{
    // ------------------------------------------------------------ Roles
    bytes32 public constant MINTER_ROLE   = keccak256("MINTER_ROLE");
    bytes32 public constant PAUSER_ROLE   = keccak256("PAUSER_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");

    // ------------------------------------------------------------ Constants
    uint256 public constant ABSOLUTE_MAX_STALENESS = 1 days;

    // ------------------------------------------------------------ Errors
    error ZeroAmount();
    error ZeroAddress();
    error NotLicensedIssuer(address caller);
    error PoRStale(uint256 updatedAt, uint256 nowTs, uint256 maxStaleness);
    error PoRStaleRound(uint80 roundId, uint80 answeredInRound);
    error PoRIncompleteRound();
    error PoRNonPositive(int256 answer);
    error InsufficientReserves(uint256 totalAfterMint, uint256 reservesScaled);
    error StalenessOutOfRange(uint256 requested, uint256 maxAllowed);

    // ------------------------------------------------------------ Events
    event PoRFeedUpdated(address indexed previous, address indexed current, uint8 decimalsCached);
    event IssuerLicenseUpdated(address indexed previous, address indexed current);
    event MaxStalenessUpdated(uint256 previous, uint256 current);
    event Minted(address indexed issuer, address indexed to, uint256 amount, uint256 reservesScaled);
    event Burned(address indexed from, uint256 amount);

    // ------------------------------------------------------------ ERC-7201 Storage
    struct RWATokenStorage {
        IProofOfReserveFeed porFeed;
        IIssuerLicense      issuerLicense;
        uint256             maxStaleness;
        uint8               porFeedDecimals;
    }

    // keccak256(abi.encode(uint256(keccak256("rwa.storage.RWAToken")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant RWA_TOKEN_STORAGE_LOCATION =
        0xdd85cfa97c47f2acd92b46e01ba9388114bdcd87e061e122e0eaa173d1c01000;

    function _getRWATokenStorage() private pure returns (RWATokenStorage storage $) {
        assembly { $.slot := RWA_TOKEN_STORAGE_LOCATION }
    }

    // ------------------------------------------------------------ Constructor / Initializer
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() { _disableInitializers(); }

    function initialize(
        string memory name_,
        string memory symbol_,
        address admin,
        address minter,
        address pauser,
        address upgrader,
        address porFeed_,
        address issuerLicense_,
        uint256 maxStaleness_
    ) external initializer {
        if (admin == address(0) || porFeed_ == address(0) || issuerLicense_ == address(0)) {
            revert ZeroAddress();
        }
        if (maxStaleness_ == 0 || maxStaleness_ > ABSOLUTE_MAX_STALENESS) {
            revert StalenessOutOfRange(maxStaleness_, ABSOLUTE_MAX_STALENESS);
        }

        __ERC20_init(name_, symbol_);
        __AccessControl_init();
        __Pausable_init();
        __UUPSUpgradeable_init();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        if (minter   != address(0)) _grantRole(MINTER_ROLE,   minter);
        if (pauser   != address(0)) _grantRole(PAUSER_ROLE,   pauser);
        if (upgrader != address(0)) _grantRole(UPGRADER_ROLE, upgrader);

        RWATokenStorage storage $ = _getRWATokenStorage();
        $.porFeed         = IProofOfReserveFeed(porFeed_);
        $.issuerLicense   = IIssuerLicense(issuerLicense_);
        $.maxStaleness    = maxStaleness_;
        $.porFeedDecimals = IProofOfReserveFeed(porFeed_).decimals();

        emit PoRFeedUpdated(address(0), porFeed_, $.porFeedDecimals);
        emit IssuerLicenseUpdated(address(0), issuerLicense_);
        emit MaxStalenessUpdated(0, maxStaleness_);
    }

    // ------------------------------------------------------------ Mint / Burn
    function mint(address to, uint256 amount)
        external
        whenNotPaused
        onlyRole(MINTER_ROLE)
    {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0)      revert ZeroAmount();

        RWATokenStorage storage $ = _getRWATokenStorage();

        if (!$.issuerLicense.isActiveIssuer(msg.sender)) {
            revert NotLicensedIssuer(msg.sender);
        }

        uint256 reservesScaledLocal = _readScaledReserves($);
        uint256 newSupply = totalSupply() + amount;
        if (newSupply > reservesScaledLocal) {
            revert InsufficientReserves(newSupply, reservesScaledLocal);
        }

        _mint(to, amount);
        emit Minted(msg.sender, to, amount, reservesScaledLocal);
    }

    function burn(uint256 amount) external whenNotPaused {
        if (amount == 0) revert ZeroAmount();
        _burn(msg.sender, amount);
        emit Burned(msg.sender, amount);
    }

    function burnFrom(address from, uint256 amount) external whenNotPaused {
        if (amount == 0) revert ZeroAmount();
        _spendAllowance(from, msg.sender, amount);
        _burn(from, amount);
        emit Burned(from, amount);
    }

    // ------------------------------------------------------------ Pausing
    function pause()   external onlyRole(PAUSER_ROLE) { _pause(); }
    function unpause() external onlyRole(PAUSER_ROLE) { _unpause(); }

    /// @dev Block all transfers when paused (mint, burn, transfer, transferFrom).
    function _update(address from, address to, uint256 value)
        internal
        virtual
        override
        whenNotPaused
    {
        super._update(from, to, value);
    }

    // ------------------------------------------------------------ Admin (Timelock)
    function setPoRFeed(address newFeed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (newFeed == address(0)) revert ZeroAddress();
        RWATokenStorage storage $ = _getRWATokenStorage();
        address prev = address($.porFeed);
        $.porFeed         = IProofOfReserveFeed(newFeed);
        $.porFeedDecimals = IProofOfReserveFeed(newFeed).decimals();
        emit PoRFeedUpdated(prev, newFeed, $.porFeedDecimals);
    }

    function setIssuerLicense(address newLicense) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (newLicense == address(0)) revert ZeroAddress();
        RWATokenStorage storage $ = _getRWATokenStorage();
        emit IssuerLicenseUpdated(address($.issuerLicense), newLicense);
        $.issuerLicense = IIssuerLicense(newLicense);
    }

    function setMaxStaleness(uint256 newValue) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (newValue == 0 || newValue > ABSOLUTE_MAX_STALENESS) {
            revert StalenessOutOfRange(newValue, ABSOLUTE_MAX_STALENESS);
        }
        RWATokenStorage storage $ = _getRWATokenStorage();
        emit MaxStalenessUpdated($.maxStaleness, newValue);
        $.maxStaleness = newValue;
    }

    // ------------------------------------------------------------ UUPS
    function _authorizeUpgrade(address /* newImplementation */)
        internal
        override
        onlyRole(UPGRADER_ROLE)
    {}

    // ------------------------------------------------------------ Views
    function porFeed() external view returns (address) {
        return address(_getRWATokenStorage().porFeed);
    }
    function issuerLicense() external view returns (address) {
        return address(_getRWATokenStorage().issuerLicense);
    }
    function maxStaleness() external view returns (uint256) {
        return _getRWATokenStorage().maxStaleness;
    }
    function porFeedDecimals() external view returns (uint8) {
        return _getRWATokenStorage().porFeedDecimals;
    }
    function reservesScaled() external view returns (uint256) {
        return _readScaledReserves(_getRWATokenStorage());
    }

    // ------------------------------------------------------------ Internals
    function _readScaledReserves(RWATokenStorage storage $) private view returns (uint256) {
        (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = $.porFeed.latestRoundData();

        if (startedAt == 0)                   revert PoRIncompleteRound();
        if (answer <= 0)                      revert PoRNonPositive(answer);
        if (updatedAt == 0)                   revert PoRIncompleteRound();
        if (answeredInRound < roundId)    revert PoRStaleRound(roundId, answeredInRound);
        if (block.timestamp - updatedAt > $.maxStaleness) {
            revert PoRStale(updatedAt, block.timestamp, $.maxStaleness);
        }

        return _scaleToTokenDecimals(uint256(answer), $.porFeedDecimals);
    }

    function _scaleToTokenDecimals(uint256 amount, uint8 feedDec) private view returns (uint256) {
        uint8 tokenDec = decimals();
        if (feedDec == tokenDec) return amount;
        if (feedDec  < tokenDec) return amount * (10 ** (tokenDec - feedDec));
        return amount / (10 ** (feedDec - tokenDec));
    }
}