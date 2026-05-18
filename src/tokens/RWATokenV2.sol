// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {RWAToken} from "./RWAToken.sol";

/// @title  RWATokenV2
/// @notice V2 upgrade. Adds a freeze list — governance can freeze specific addresses'
///         transfers, useful for sanctions/regulatory compliance on RWAs.
/// @dev    Storage-layout rule: the V2 namespaced struct strictly APPENDS to V1.
///         No reordering, no insertion, no type changes.
/// @custom:storage-location erc7201:rwa.storage.RWATokenV2
contract RWATokenV2 is RWAToken {
    bytes32 public constant FREEZER_ROLE = keccak256("FREEZER_ROLE");

    error AccountFrozen(address account);

    event AccountFrozenSet(address indexed account, bool frozen);

    /// @custom:storage-location erc7201:rwa.storage.RWATokenV2
    struct RWATokenV2Storage {
        mapping(address => bool) frozen;
    }

    // keccak256(abi.encode(uint256(keccak256("rwa.storage.RWATokenV2")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant RWA_TOKEN_V2_STORAGE_LOCATION =
        0x3a91f9769d062d6784eda99db897da7207a85c3e0e94fb4d51565839bb101600;

    function _getV2Storage() private pure returns (RWATokenV2Storage storage $) {
        assembly { $.slot := RWA_TOKEN_V2_STORAGE_LOCATION }
    }

    /// @notice Re-initializer for V2-specific state. `reinitializer(2)` ensures
    ///         it can only run once, and only on accounts that finished initialize().
    function initializeV2(address freezer) external reinitializer(2) {
        if (freezer != address(0)) _grantRole(FREEZER_ROLE, freezer);
    }

    function setFrozen(address account, bool frozen_) external onlyRole(FREEZER_ROLE) {
        _getV2Storage().frozen[account] = frozen_;
        emit AccountFrozenSet(account, frozen_);
    }

    function isFrozen(address account) external view returns (bool) {
        return _getV2Storage().frozen[account];
    }

    /// @dev V2 transfer hook: block frozen senders/recipients (mint/burn excluded
    ///      so governance can still seize funds via burnFrom on the frozen address).
    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0)) {
            RWATokenV2Storage storage $ = _getV2Storage();
            if ($.frozen[from]) revert AccountFrozen(from);
            if ($.frozen[to])   revert AccountFrozen(to);
        }
        super._update(from, to, value);
    }
}
