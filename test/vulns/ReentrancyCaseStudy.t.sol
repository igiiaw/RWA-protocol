// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}            from "forge-std/Test.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// ============================== VULNERABLE ==================================
/// @dev Classic single-function reentrancy. State updated AFTER external call.
contract VulnerableEscrow {
    mapping(address => uint256) public balances;

    function deposit() external payable { balances[msg.sender] += msg.value; }

    function withdraw() external {
        uint256 amount = balances[msg.sender];
        require(amount > 0, "no balance");
        // BUG: external call before state update
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
        balances[msg.sender] = 0;
    }
}

contract Attacker {
    VulnerableEscrow public victim;
    constructor(VulnerableEscrow v) payable { victim = v; }

    function attack() external payable {
        victim.deposit{value: 1 ether}();
        victim.withdraw();
    }

    receive() external payable {
        if (address(victim).balance >= 1 ether) {
            victim.withdraw();
        }
    }
}

/// ============================== FIXED =======================================
contract FixedEscrow is ReentrancyGuard {
    mapping(address => uint256) public balances;

    function deposit() external payable { balances[msg.sender] += msg.value; }

    function withdraw() external nonReentrant {
        uint256 amount = balances[msg.sender];
        require(amount > 0, "no balance");
        // FIX: zero out balance BEFORE external call (CEI), guarded as defense-in-depth
        balances[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
    }
}

contract FixedAttacker {
    FixedEscrow public victim;
    constructor(FixedEscrow v) { victim = v; }
    function attack() external {
        victim.deposit{value: 1 ether}();
        victim.withdraw();
    }
    receive() external payable {
        if (address(victim).balance > 0) victim.withdraw(); // will revert
    }
}

/// ============================== TESTS =======================================
contract ReentrancyCaseStudy is Test {
    VulnerableEscrow vuln;
    FixedEscrow      fixed_;

    function setUp() public {
        vuln   = new VulnerableEscrow();
        fixed_ = new FixedEscrow();
        address other = makeAddr("other");
        vm.deal(other, 10 ether);
        vm.prank(other); vuln.deposit{value: 5 ether}();
        vm.prank(other); fixed_.deposit{value: 5 ether}();
    }

    function test_VulnerableEscrow_DrainedByReentrancy() public {
        Attacker atk = new Attacker(VulnerableEscrow(address(vuln)));
        vm.deal(address(atk), 1 ether);
        atk.attack();
        // Attacker drains everything: 5 ETH stolen + 1 ETH original deposit returned
        assertEq(address(atk).balance, 6 ether);
        assertEq(address(vuln).balance, 0);
    }

    function test_FixedEscrow_DepositWithdrawWorks() public {
        address al = makeAddr("alice2");
        vm.deal(al, 1 ether);
        vm.prank(al); fixed_.deposit{value: 1 ether}();
        assertEq(fixed_.balances(al), 1 ether);
        vm.prank(al); fixed_.withdraw();
        assertEq(al.balance, 1 ether);
        assertEq(fixed_.balances(al), 0);
    }

    function test_FixedEscrow_ReentrancyAttempt_Reverts() public {
        FixedAttacker atk = new FixedAttacker(fixed_);
        vm.deal(address(atk), 1 ether);
        vm.expectRevert(); // ReentrancyGuard: reentrant call
        atk.attack();
    }

    function test_FixedEscrow_BalanceUntouchedByFailedAttack() public {
        FixedAttacker atk = new FixedAttacker(fixed_);
        vm.deal(address(atk), 1 ether);
        try atk.attack() {} catch {}
        // 5 ETH from "other" still in the contract
        assertEq(address(fixed_).balance, 5 ether);
    }
}
