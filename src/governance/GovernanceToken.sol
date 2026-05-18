// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20}        from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit}  from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {ERC20Votes}   from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import {Nonces}       from "@openzeppelin/contracts/utils/Nonces.sol";

/// @title  GovernanceToken
/// @notice ERC-20 + Permit + Votes governance token. Fixed supply minted at construction.
contract GovernanceToken is ERC20, ERC20Permit, ERC20Votes {
    error ZeroAddress();
    error ZeroSupply();

    constructor(address recipient, uint256 initialSupply)
        ERC20("RWA Governance Token", "gRWA")
        ERC20Permit("RWA Governance Token")
    {
        if (recipient == address(0)) revert ZeroAddress();
        if (initialSupply == 0)      revert ZeroSupply();
        _mint(recipient, initialSupply);
    }

    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Votes)
    {
        super._update(from, to, value);
    }

    function nonces(address owner)
        public
        view
        override(ERC20Permit, Nonces)
        returns (uint256)
    {
        return super.nonces(owner);
    }
}
