// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}      from "../helpers/BaseTest.sol";
import {MerkleAirdrop} from "src/airdrop/MerkleAirdrop.sol";

contract MerkleAirdrop_Unit is BaseTest {
    MerkleAirdrop internal airdrop;
    bytes32       internal merkleRoot;

    // Two claimants (alice, bob) — we hash leaves and pair them into a root.
    uint256 internal constant AMT_ALICE = 100e18;
    uint256 internal constant AMT_BOB   = 50e18;

    function setUp() public {
        _deployCore();
        // Build a 2-leaf Merkle tree:
        //   leaf_a = keccak256(keccak256(abi.encode(0, alice, AMT_ALICE)))  (double-hash per OZ standard)
        //   leaf_b = keccak256(keccak256(abi.encode(1, bob,   AMT_BOB)))
        //   root   = keccak256(sorted_pair(leaf_a, leaf_b))
        bytes32 leafA = _leaf(0, alice, AMT_ALICE);
        bytes32 leafB = _leaf(1, bob,   AMT_BOB);
        merkleRoot = _hashPair(leafA, leafB);

        // Deploy airdrop holding gov tokens
        airdrop = new MerkleAirdrop(
            gov,
            merkleRoot,
            uint64(block.timestamp + 30 days),
            address(timelock),    // treasury
            address(timelock)     // admin
        );
        // Fund the airdrop
        vm.prank(deployer);
        gov.transfer(address(airdrop), 1_000e18);
    }

    function _leaf(uint256 index, address account, uint256 amount) internal pure returns (bytes32) {
        return keccak256(bytes.concat(keccak256(abi.encode(index, account, amount))));
    }

    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b
            ? keccak256(abi.encodePacked(a, b))
            : keccak256(abi.encodePacked(b, a));
    }

    function _proofForAlice() internal view returns (bytes32[] memory proof) {
        proof = new bytes32[](1);
        proof[0] = _leaf(1, bob, AMT_BOB); // bob's leaf is alice's sibling
    }

    function _proofForBob() internal view returns (bytes32[] memory proof) {
        proof = new bytes32[](1);
        proof[0] = _leaf(0, alice, AMT_ALICE);
    }

    // ----- Tests -----
    function test_Claim_Success() public {
        bytes32[] memory proof = _proofForAlice();
        uint256 aliceBefore = gov.balanceOf(alice);
        airdrop.claim(0, alice, AMT_ALICE, proof);
        assertEq(gov.balanceOf(alice), aliceBefore + AMT_ALICE);
        assertTrue(airdrop.isClaimed(0));
    }

    function test_Claim_RevertOnInvalidProof() public {
        // Wrong proof (use bob's proof for alice's claim)
        bytes32[] memory wrongProof = _proofForBob();
        vm.expectRevert(MerkleAirdrop.InvalidProof.selector);
        airdrop.claim(0, alice, AMT_ALICE, wrongProof);
    }

    function test_Claim_RevertOnDoubleClaim() public {
        bytes32[] memory proof = _proofForAlice();
        airdrop.claim(0, alice, AMT_ALICE, proof);
        vm.expectRevert(abi.encodeWithSelector(
            MerkleAirdrop.AlreadyClaimed.selector, uint256(0)
        ));
        airdrop.claim(0, alice, AMT_ALICE, proof);
    }

    function test_Claim_RevertAfterDeadline() public {
        bytes32[] memory proof = _proofForAlice();
        vm.warp(block.timestamp + 31 days);
        vm.expectRevert();
        airdrop.claim(0, alice, AMT_ALICE, proof);
    }

    function test_Pause_BlocksClaim() public {
        vm.prank(address(timelock));
        airdrop.pause();
        bytes32[] memory proof = _proofForAlice();
        vm.expectRevert(); // Pausable: paused
        airdrop.claim(0, alice, AMT_ALICE, proof);
    }

    function test_Sweep_RevertBeforeDeadline() public {
        vm.expectRevert();
        vm.prank(address(timelock));
        airdrop.sweep();
    }

    function test_Sweep_TransfersToTreasury() public {
        // Alice claims, leaving residual; warp past deadline; sweep.
        airdrop.claim(0, alice, AMT_ALICE, _proofForAlice());
        uint256 residual = gov.balanceOf(address(airdrop));
        assertGt(residual, 0);

        uint256 treasuryBefore = gov.balanceOf(address(timelock));
        vm.warp(block.timestamp + 31 days);
        vm.prank(address(timelock));
        airdrop.sweep();

        assertEq(gov.balanceOf(address(airdrop)), 0);
        assertEq(gov.balanceOf(address(timelock)), treasuryBefore + residual);
    }
}
