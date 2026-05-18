// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @notice Chainlink AggregatorV3-compatible interface for Proof-of-Reserve feeds.
///         Named separately from price feeds for semantic clarity at the call site.
interface IProofOfReserveFeed {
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

    function decimals() external view returns (uint8);
    function description() external view returns (string memory);
}
