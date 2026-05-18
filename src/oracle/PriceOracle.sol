// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IPriceOracle} from "../interfaces/IPriceOracle.sol";

interface IAggregatorV3 {
    function decimals() external view returns (uint8);
    function description() external view returns (string memory);
    function latestRoundData()
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        );
}

/// @title  PriceOracle
/// @notice Chainlink price-feed adapter with per-feed staleness, L2 sequencer
///         uptime check, and 18-decimal price normalization.
contract PriceOracle is AccessControl, IPriceOracle {
    bytes32 public constant FEED_MANAGER_ROLE = keccak256("FEED_MANAGER_ROLE");

    uint256 public constant DEFAULT_STALENESS  = 3_600;
    uint256 public constant ABSOLUTE_MAX_STALE = 1 days;
    uint256 public constant SEQ_GRACE_PERIOD   = 3_600;
    uint8   public constant TARGET_DECIMALS    = 18;

    struct FeedConfig {
        IAggregatorV3 feed;
        uint8         feedDecimals;
        uint8         tokenDecimals;
        uint64        maxStaleness;
    }

    mapping(address => FeedConfig) public feeds;
    IAggregatorV3 public sequencerUptimeFeed;

    error ZeroAddress();
    error TokenNotConfigured(address token);
    error FeedDecimalsTooLarge(uint8 decimals_);
    error TokenDecimalsTooLarge(uint8 decimals_);
    error StalenessOutOfRange(uint256 requested, uint256 maxAllowed);
    error PriceNonPositive(int256 answer);
    error PriceStale(uint256 updatedAt, uint256 nowTs, uint256 maxStaleness);
    error PriceStaleRound(uint80 roundId, uint80 answeredInRound);
    error PriceIncompleteRound();
    error SequencerDown();
    error SequencerGracePeriod(uint256 startedAt, uint256 nowTs, uint256 grace);
    error SequencerInvalidRound();

    event FeedSet(
        address indexed token,
        address indexed feed,
        uint8 feedDecimals,
        uint8 tokenDecimals,
        uint64 maxStaleness
    );
    event FeedRemoved(address indexed token, address indexed feed);
    event SequencerFeedUpdated(address indexed previous, address indexed current);

    constructor(address admin, address sequencerFeed_) {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(FEED_MANAGER_ROLE,  admin);
        sequencerUptimeFeed = IAggregatorV3(sequencerFeed_);
        emit SequencerFeedUpdated(address(0), sequencerFeed_);
    }

    function setFeed(
        address token,
        address feed_,
        uint64  maxStaleness_
    ) external onlyRole(FEED_MANAGER_ROLE) {
        if (token == address(0) || feed_ == address(0)) revert ZeroAddress();
        if (maxStaleness_ != 0 && maxStaleness_ > ABSOLUTE_MAX_STALE) {
            revert StalenessOutOfRange(maxStaleness_, ABSOLUTE_MAX_STALE);
        }

        uint8 fDec = IAggregatorV3(feed_).decimals();
        if (fDec > 36) revert FeedDecimalsTooLarge(fDec);

        uint8 tDec = IERC20Metadata(token).decimals();
        if (tDec > 36) revert TokenDecimalsTooLarge(tDec);

        feeds[token] = FeedConfig({
            feed:          IAggregatorV3(feed_),
            feedDecimals:  fDec,
            tokenDecimals: tDec,
            maxStaleness:  maxStaleness_
        });
        emit FeedSet(token, feed_, fDec, tDec, maxStaleness_);
    }

    function removeFeed(address token) external onlyRole(FEED_MANAGER_ROLE) {
        FeedConfig memory cfg = feeds[token];
        if (address(cfg.feed) == address(0)) revert TokenNotConfigured(token);
        delete feeds[token];
        emit FeedRemoved(token, address(cfg.feed));
    }

    function setSequencerFeed(address sequencerFeed_) external onlyRole(DEFAULT_ADMIN_ROLE) {
        emit SequencerFeedUpdated(address(sequencerUptimeFeed), sequencerFeed_);
        sequencerUptimeFeed = IAggregatorV3(sequencerFeed_);
    }

    /// @inheritdoc IPriceOracle
    function getPrice(address token) public view returns (uint256 priceE18) {
        FeedConfig memory cfg = feeds[token];
        if (address(cfg.feed) == address(0)) revert TokenNotConfigured(token);

        _checkSequencer();

        (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = cfg.feed.latestRoundData();

        if (startedAt == 0)            revert PriceIncompleteRound();
        if (answer <= 0)               revert PriceNonPositive(answer);
        if (updatedAt == 0)            revert PriceIncompleteRound();
        if (answeredInRound < roundId) revert PriceStaleRound(roundId, answeredInRound);

        uint256 staleness = cfg.maxStaleness == 0
            ? DEFAULT_STALENESS
            : uint256(cfg.maxStaleness);
        if (block.timestamp - updatedAt > staleness) {
            revert PriceStale(updatedAt, block.timestamp, staleness);
        }

        priceE18 = _scaleTo18(uint256(answer), cfg.feedDecimals);
    }

    /// @inheritdoc IPriceOracle
    function getValueE18(address token, uint256 amount) external view returns (uint256) {
        FeedConfig memory cfg = feeds[token];
        if (address(cfg.feed) == address(0)) revert TokenNotConfigured(token);

        uint256 priceE18 = getPrice(token);
        return (amount * priceE18) / (10 ** cfg.tokenDecimals);
    }

    function _checkSequencer() private view {
        IAggregatorV3 seqFeed = sequencerUptimeFeed;
        if (address(seqFeed) == address(0)) return;

        (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound) =
            seqFeed.latestRoundData();

        if (startedAt == 0 || updatedAt == 0) revert SequencerInvalidRound();
        if (answeredInRound < roundId) revert SequencerInvalidRound();
        if (answer != 0)               revert SequencerDown();

        uint256 elapsed = block.timestamp - startedAt;
        if (elapsed <= SEQ_GRACE_PERIOD) {
            revert SequencerGracePeriod(startedAt, block.timestamp, SEQ_GRACE_PERIOD);
        }
    }

    function _scaleTo18(uint256 amount, uint8 fromDecimals) private pure returns (uint256) {
        if (fromDecimals == TARGET_DECIMALS) return amount;
        if (fromDecimals  < TARGET_DECIMALS) return amount * (10 ** (TARGET_DECIMALS - fromDecimals));
        return amount / (10 ** (fromDecimals - TARGET_DECIMALS));
    }
}