// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20}          from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}       from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {AccessControl}   from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IRewardVault {
    function notifyRewardAmount(uint256 amount) external;
}

/// @title  RewardDistributor
/// @notice Streams yield (RWAToken) into RWAVault linearly over `rewardDuration`.
contract RewardDistributor is AccessControl, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant FUNDER_ROLE = keccak256("FUNDER_ROLE");

    IERC20         public immutable rewardToken;
    IRewardVault   public immutable vault;

    uint256 public rewardRate;
    uint256 public rewardDuration;
    uint256 public periodFinish;
    uint256 public lastDripAt;
    uint256 public unstreamedReserve;

    error ZeroAddress();
    error ZeroAmount();
    error ZeroDuration();
    error EpochActive(uint256 periodFinish, uint256 nowTs);
    error InsufficientBalance(uint256 needed, uint256 actual);

    event RewardFunded(address indexed funder, uint256 amount);
    event EpochStarted(uint256 amount, uint256 duration, uint256 rate, uint256 periodFinish);
    event Dripped(address indexed caller, uint256 amount, uint256 newPeriodFinish);
    event RewardRecovered(address indexed to, uint256 amount);

    constructor(address rewardToken_, address vault_, address admin) {
        if (rewardToken_ == address(0) || vault_ == address(0) || admin == address(0)) {
            revert ZeroAddress();
        }
        rewardToken = IERC20(rewardToken_);
        vault       = IRewardVault(vault_);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(FUNDER_ROLE,        admin);
    }

    function fund(uint256 amount) external onlyRole(FUNDER_ROLE) nonReentrant {
        if (amount < 1) revert ZeroAmount();
        rewardToken.safeTransferFrom(msg.sender, address(this), amount);
        unstreamedReserve += amount;
        emit RewardFunded(msg.sender, amount);
    }

    function startEpoch(uint256 amount, uint256 duration)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        nonReentrant
    {
        if (amount < 1)   revert ZeroAmount();
        if (duration < 1) revert ZeroDuration();
        if (block.timestamp < periodFinish) {
            revert EpochActive(periodFinish, block.timestamp);
        }
        if (amount > unstreamedReserve) {
            revert InsufficientBalance(amount, unstreamedReserve);
        }

        unstreamedReserve -= amount;
        rewardRate     = amount / duration;
        rewardDuration = duration;
        periodFinish   = block.timestamp + duration;
        lastDripAt     = block.timestamp;

        emit EpochStarted(amount, duration, rewardRate, periodFinish);
    }

    function drip() external nonReentrant returns (uint256 amount) {
        amount = pendingDrip();
        if (amount < 1) return 0;

        uint256 nowCapped = block.timestamp < periodFinish ? block.timestamp : periodFinish;
        lastDripAt = nowCapped;

        rewardToken.safeTransfer(address(vault), amount);
        vault.notifyRewardAmount(amount);

        emit Dripped(msg.sender, amount, periodFinish);
    }

    function pendingDrip() public view returns (uint256) {
        uint256 nowCapped = block.timestamp < periodFinish ? block.timestamp : periodFinish;
        if (nowCapped <= lastDripAt) return 0;
        return rewardRate * (nowCapped - lastDripAt);
    }

    function recoverUnstreamed(address to, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        nonReentrant
    {
        if (to == address(0)) revert ZeroAddress();
        if (amount < 1)       revert ZeroAmount();
        if (amount > unstreamedReserve) {
            revert InsufficientBalance(amount, unstreamedReserve);
        }
        unstreamedReserve -= amount;
        rewardToken.safeTransfer(to, amount);
        emit RewardRecovered(to, amount);
    }
}