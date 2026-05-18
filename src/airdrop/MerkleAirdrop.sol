// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20}          from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}       from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {AccessControl}   from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable}        from "@openzeppelin/contracts/utils/Pausable.sol";
import {MerkleProof}     from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title  MerkleAirdrop
/// @notice Distributes a fixed token allocation against a Merkle root. Root is
///         immutable post-deploy. Governance can pause and (after deadline) sweep
///         unclaimed tokens to the Treasury.
/// @dev    Bitmap-packed claim tracking; double-hashed leaves per OZ standard.
contract MerkleAirdrop is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public immutable merkleRoot;
    IERC20  public immutable token;
    uint64  public immutable claimDeadline;
    address public immutable treasury;

    mapping(uint256 => uint256) private claimedBitmap;

    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    error ZeroAddress();
    error ZeroRoot();
    error DeadlineInPast(uint64 deadline, uint256 nowTs);
    error AlreadyClaimed(uint256 index);
    error ClaimWindowClosed(uint256 nowTs, uint64 deadline);
    error InvalidProof();
    error SweepBeforeDeadline(uint256 nowTs, uint64 deadline);
    error NothingToSweep();

    event Claimed(uint256 indexed index, address indexed account, uint256 amount);
    event Swept(address indexed to, uint256 amount);

    constructor(
        IERC20 token_,
        bytes32 merkleRoot_,
        uint64  claimDeadline_,
        address treasury_,
        address admin
    ) {
        if (address(token_) == address(0)) revert ZeroAddress();
        if (treasury_ == address(0))       revert ZeroAddress();
        if (admin == address(0))           revert ZeroAddress();
        if (merkleRoot_ == bytes32(0))     revert ZeroRoot();
        if (claimDeadline_ <= block.timestamp) {
            revert DeadlineInPast(claimDeadline_, block.timestamp);
        }
        token         = token_;
        merkleRoot    = merkleRoot_;
        claimDeadline = claimDeadline_;
        treasury      = treasury_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(PAUSER_ROLE,        admin);
    }

    function isClaimed(uint256 index) public view returns (bool) {
        uint256 word = claimedBitmap[index >> 8];
        uint256 mask = 1 << (index & 0xff);
        return word & mask == mask;
    }

    function claim(
        uint256 index,
        address account,
        uint256 amount,
        bytes32[] calldata proof
    ) external whenNotPaused nonReentrant {
        if (block.timestamp > claimDeadline) {
            revert ClaimWindowClosed(block.timestamp, claimDeadline);
        }
        if (isClaimed(index)) revert AlreadyClaimed(index);

        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(index, account, amount))));
        if (!MerkleProof.verifyCalldata(proof, merkleRoot, leaf)) revert InvalidProof();

        claimedBitmap[index >> 8] |= (1 << (index & 0xff));

        token.safeTransfer(account, amount);
        emit Claimed(index, account, amount);
    }

    function pause()   external onlyRole(PAUSER_ROLE) { _pause(); }
    function unpause() external onlyRole(PAUSER_ROLE) { _unpause(); }

    /// @notice Sweep unclaimed tokens to the Treasury after the deadline.
    function sweep() external onlyRole(DEFAULT_ADMIN_ROLE) nonReentrant {
        if (block.timestamp <= claimDeadline) {
            revert SweepBeforeDeadline(block.timestamp, claimDeadline);
        }
        uint256 bal = token.balanceOf(address(this));
        if (bal < 1) revert NothingToSweep();
        token.safeTransfer(treasury, bal);
        emit Swept(treasury, bal);
    }
}