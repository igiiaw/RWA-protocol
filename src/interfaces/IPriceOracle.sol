// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IPriceOracle {
    /// @notice Returns the price of `token` quoted in USD, normalized to 18 decimals.
    /// @dev    Reverts on stale feed, sequencer down, sequencer-recently-up,
    ///         non-positive price, incomplete round, or unconfigured token.
    function getPrice(address token) external view returns (uint256 priceE18);

    /// @notice Returns the value of `amount` of `token` in USD, normalized to 18 decimals.
    function getValueE18(address token, uint256 amount) external view returns (uint256 valueE18);
}
