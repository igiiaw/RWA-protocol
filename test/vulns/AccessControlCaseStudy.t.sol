// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}           from "forge-std/Test.sol";
import {AccessControl}  from "@openzeppelin/contracts/access/AccessControl.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

/// ============================== VULNERABLE ==================================
/// @dev Uses tx.origin for authorization — phishable via malicious intermediate contract.
contract VulnerableVault {
    address public owner;
    uint256 public balance;
    constructor() { owner = msg.sender; balance = 100 ether; }

    function withdrawAll(address to) external {
        // BUG: tx.origin lets a user be tricked into authorizing a withdrawal
        require(tx.origin == owner, "not owner");
        uint256 amt = balance;
        balance = 0;
        payable(to).transfer(amt);
    }

    receive() external payable {}
}

contract Phisher {
    VulnerableVault public victim;
    constructor(VulnerableVault v) { victim = v; }
    function honeypot() external {
        victim.withdrawAll(address(this));
    }
    receive() external payable {}
}

/// ============================== FIXED =======================================
contract FixedVault is AccessControl {
    bytes32 public constant WITHDRAWER_ROLE = keccak256("WITHDRAWER_ROLE");
    uint256 public balance;

    constructor(address admin) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(WITHDRAWER_ROLE, admin);
        balance = 100 ether;
    }

    function withdrawAll(address to) external onlyRole(WITHDRAWER_ROLE) {
        // FIX: msg.sender + role check; tx.origin not used.
        uint256 amt = balance;
        balance = 0;
        payable(to).transfer(amt);
    }

    receive() external payable {}
}

contract FixedPhisher {
    FixedVault public victim;
    constructor(FixedVault v) { victim = v; }
    function honeypot() external {
        victim.withdrawAll(address(this));
    }
    receive() external payable {}
}

/// ============================== TESTS =======================================
contract AccessControlCaseStudy is Test {
    VulnerableVault vuln;
    FixedVault      fixed_;
    address ownerEOA = makeAddr("owner");
    address attackerEOA = makeAddr("attacker");

    function setUp() public {
        // FIX: set tx.origin == ownerEOA when constructing so owner is the EOA,
        // not the test contract. Otherwise the contract's owner = address(this).
        vm.prank(ownerEOA, ownerEOA);
        vuln = new VulnerableVault();
        vm.deal(address(vuln), 100 ether);

        fixed_ = new FixedVault(ownerEOA);
        vm.deal(address(fixed_), 100 ether);
    }

    function test_VulnerableVault_DrainedViaTxOriginPhishing() public {
        Phisher p = new Phisher(vuln);
        // FIX: two-arg vm.prank sets BOTH msg.sender AND tx.origin to ownerEOA.
        // The vulnerable contract reads tx.origin; vm.prank(addr) alone leaves
        // tx.origin as the default forge origin, so the require fails.
        vm.prank(ownerEOA, ownerEOA);
        p.honeypot();
        assertEq(address(p).balance, 100 ether);
        assertEq(vuln.balance(), 0);
    }

    function test_FixedVault_OwnerCanWithdraw() public {
        vm.prank(ownerEOA);
        fixed_.withdrawAll(ownerEOA);
        assertEq(ownerEOA.balance, 100 ether);
    }

    function test_FixedVault_AttackerCannotWithdraw() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attackerEOA, fixed_.WITHDRAWER_ROLE()
        ));
        vm.prank(attackerEOA);
        fixed_.withdrawAll(attackerEOA);
    }

    function test_FixedVault_PhishingAttemptFails() public {
        // Same phishing pattern, but FixedVault checks msg.sender, not tx.origin.
        FixedPhisher p = new FixedPhisher(fixed_);
        vm.expectRevert();
        vm.prank(ownerEOA, ownerEOA);
        p.honeypot();
    }
}
