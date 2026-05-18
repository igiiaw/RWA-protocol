// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC4626}         from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {ERC20}           from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20}          from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata}  from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {AccessControl}   from "@openzeppelin/contracts/access/AccessControl.sol";

/// @title  RWAVault
/// @notice ERC-4626 yield vault for RWAToken. Yield arrives via direct asset
///         transfers from the RewardDistributor; share price inflates automatically
///         since totalAssets() == asset.balanceOf(this).
/// @dev    Inflation defense: _decimalsOffset() = 6.
contract RWAVault is ERC4626, AccessControl {
    bytes32 public constant DISTRIBUTOR_ROLE = keccak256("DISTRIBUTOR_ROLE");

    uint8 private constant DECIMALS_OFFSET = 6;

    error ZeroAddress();

    event RewardNotified(address indexed distributor, uint256 amount, uint256 newTotalAssets);

    constructor(IERC20 asset_, address admin)
        ERC20(
            string.concat("Vault ", IERC20Metadata(address(asset_)).name()),
            string.concat("v",     IERC20Metadata(address(asset_)).symbol())
        )
        ERC4626(asset_)
    {
        if (admin == address(0)) revert ZeroAddress();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    function _decimalsOffset() internal pure override returns (uint8) {
        return DECIMALS_OFFSET;
    }

    /// @notice Hook for the distributor to record a reward delivery for indexing.
    /// @dev    Tokens are already in the vault before this call (push pattern).
    ///         Share price has already inflated proportionally.
    function notifyRewardAmount(uint256 amount) external onlyRole(DISTRIBUTOR_ROLE) {
        emit RewardNotified(msg.sender, amount, totalAssets());
    }
}
