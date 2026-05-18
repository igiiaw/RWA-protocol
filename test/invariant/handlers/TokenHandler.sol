// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}     from "forge-std/Test.sol";
import {RWAToken} from "src/tokens/RWAToken.sol";

/// @notice Handler that calls RWAToken through its proxy. Required because
///         `targetSelector` on the proxy address fails: Foundry inspects the
///         proxy's bytecode, which doesn't expose the implementation's selectors.
contract TokenHandler is Test {
    RWAToken public token;
    address[] public holders;

    constructor(RWAToken t, address[] memory holders_) {
        token = t;
        holders = holders_;
    }

    function transfer(uint256 fromIdx, uint256 toIdx, uint256 amount) external {
        address from = holders[bound(fromIdx, 0, holders.length - 1)];
        address to   = holders[bound(toIdx,   0, holders.length - 1)];
        uint256 bal = token.balanceOf(from);
        if (bal == 0) return;
        amount = bound(amount, 0, bal);
        vm.prank(from);
        try token.transfer(to, amount) {} catch {}
    }

    function burn(uint256 fromIdx, uint256 amount) external {
        address from = holders[bound(fromIdx, 0, holders.length - 1)];
        uint256 bal = token.balanceOf(from);
        if (bal == 0) return;
        amount = bound(amount, 0, bal);
        vm.prank(from);
        try token.burn(amount) {} catch {}
    }
}
