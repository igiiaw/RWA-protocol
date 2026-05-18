// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}     from "forge-std/Test.sol";
import {RWAVault} from "src/vault/RWAVault.sol";
import {RWAToken} from "src/tokens/RWAToken.sol";

contract VaultHandler is Test {
    RWAVault public vault;
    RWAToken public asset;
    address[] public actors;
    address internal currentActor;
    uint256 public ghost_donatedToVault;

    modifier useActor(uint256 idx) {
        currentActor = actors[bound(idx, 0, actors.length - 1)];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    constructor(RWAVault v, RWAToken a, address[] memory actors_) {
        vault = v; asset = a; actors = actors_;
    }

    function deposit(uint256 actorIdx, uint256 amount) external useActor(actorIdx) {
        amount = bound(amount, 1, 1e22);
        deal(address(asset), currentActor, amount);
        asset.approve(address(vault), amount);
        try vault.deposit(amount, currentActor) {} catch {}
    }

    function withdraw(uint256 actorIdx, uint256 amount) external useActor(actorIdx) {
        uint256 maxOut = vault.maxWithdraw(currentActor);
        if (maxOut == 0) return;
        amount = bound(amount, 1, maxOut);
        try vault.withdraw(amount, currentActor, currentActor) {} catch {}
    }

    /// @notice Donate directly to the vault — this is the inflation-attack vector.
    function donate(uint256 amount) external {
        amount = bound(amount, 1, 1e20);
        deal(address(asset), address(this), amount);
        asset.transfer(address(vault), amount);
        ghost_donatedToVault += amount;
    }
}
