// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20}           from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20}          from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20}       from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title  RWAmmPool
/// @notice Constant-product AMM (x*y=k) with 0.3% LP fee. Single canonical pool
///         for (token0, token1); LP token is this contract itself.
/// @dev    Patterns: Checks-Effects-Interactions (with post-condition K-validation
///         on swap), Reentrancy Guard. Math is in raw token units; no decimal
///         normalization. Does NOT support fee-on-transfer or rebasing tokens.
contract RWAmmPool is ERC20, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ============================================================ Constants
    uint256 public constant MINIMUM_LIQUIDITY = 1_000;
    uint256 public constant FEE_NUMERATOR     = 997;     // 0.3% LP fee
    uint256 public constant FEE_DENOMINATOR   = 1_000;

    // ============================================================ Immutables
    IERC20 public immutable token0;
    IERC20 public immutable token1;

    // ============================================================ Storage
    /// @dev Single slot: reserve0 (112) + reserve1 (112) + blockTimestampLast (32) = 256.
    uint112 private _reserve0;
    uint112 private _reserve1;
    uint32  private _blockTimestampLast;

    // ============================================================ Errors
    error ZeroAddress();
    error IdenticalTokens();
    error InsufficientInputAmount();
    error InsufficientOutputAmount();
    error InsufficientLiquidity();
    error InsufficientLiquidityMinted();
    error InsufficientLiquidityBurned();
    error InvalidRecipient();
    error InvalidTokenIn(address tokenIn);
    error KInvariantViolated(uint256 kBefore, uint256 kAfter);
    error SlippageA(uint256 actual, uint256 min);
    error SlippageB(uint256 actual, uint256 min);
    error DeadlineExpired(uint256 deadline, uint256 nowTs);
    error ReservesOverflow();

    // ============================================================ Events
    event Mint(address indexed sender, address indexed to, uint256 amount0, uint256 amount1, uint256 liquidity);
    event Burn(address indexed sender, address indexed to, uint256 amount0, uint256 amount1, uint256 liquidity);
    event Swap(
        address indexed sender,
        address indexed to,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out
    );
    event Sync(uint112 reserve0, uint112 reserve1);

    // ============================================================ Modifiers
    modifier ensure(uint256 deadline) {
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        _;
    }

    // ============================================================ Constructor
    constructor(address tokenA, address tokenB) ERC20("RWAmm LP", "RWAmm-LP") {
        if (tokenA == address(0) || tokenB == address(0)) revert ZeroAddress();
        if (tokenA == tokenB) revert IdenticalTokens();
        (address t0, address t1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        token0 = IERC20(t0);
        token1 = IERC20(t1);
    }

    // ============================================================ Views
    function getReserves()
        public
        view
        returns (uint112 reserve0, uint112 reserve1, uint32 blockTimestampLast)
    {
        return (_reserve0, _reserve1, _blockTimestampLast);
    }

    function quote(uint256 amountA, uint256 reserveA, uint256 reserveB)
        public
        pure
        returns (uint256 amountB)
    {
        // slither-disable-next-line incorrect-equality
        if (amountA == 0)                   revert InsufficientInputAmount();
        // slither-disable-next-line incorrect-equality
        if (reserveA == 0 || reserveB == 0) revert InsufficientLiquidity();
        amountB = (amountA * reserveB) / reserveA;
    }

    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut)
        public
        pure
        returns (uint256 amountOut)
    {
        // slither-disable-next-line incorrect-equality
        if (amountIn == 0)                     revert InsufficientInputAmount();
        // slither-disable-next-line incorrect-equality
        if (reserveIn == 0 || reserveOut == 0) revert InsufficientLiquidity();
        uint256 amountInWithFee = amountIn * FEE_NUMERATOR;
        uint256 numerator       = amountInWithFee * reserveOut;
        uint256 denominator     = (reserveIn * FEE_DENOMINATOR) + amountInWithFee;
        amountOut = numerator / denominator;
    }

    // ============================================================ Liquidity
    
    // slither-disable-next-line reentrancy-no-eth
    function addLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min,
        address to,
        uint256 deadline
    )
        external
        nonReentrant
        ensure(deadline)
        returns (uint256 amount0Used, uint256 amount1Used, uint256 liquidity)
    {
        // slither-disable-next-line incorrect-equality
        if (to == address(0)) revert InvalidRecipient();

        (uint112 r0, uint112 r1, ) = getReserves();
        (amount0Used, amount1Used) =
            _calcOptimal(amount0Desired, amount1Desired, amount0Min, amount1Min, r0, r1);

        token0.safeTransferFrom(msg.sender, address(this), amount0Used);
        token1.safeTransferFrom(msg.sender, address(this), amount1Used);

        liquidity = _mintLP(to);
    }

    function removeLiquidity(
        uint256 liquidity,
        uint256 amount0Min,
        uint256 amount1Min,
        address to,
        uint256 deadline
    )
        external
        nonReentrant
        ensure(deadline)
        returns (uint256 amount0Out, uint256 amount1Out)
    {
        // slither-disable-next-line incorrect-equality
        if (to == address(0))   revert InvalidRecipient();
        // slither-disable-next-line incorrect-equality
        if (liquidity == 0)     revert InsufficientLiquidityBurned();

        _transfer(msg.sender, address(this), liquidity);
        (amount0Out, amount1Out) = _burnLP(to);

        if (amount0Out < amount0Min) revert SlippageA(amount0Out, amount0Min);
        if (amount1Out < amount1Min) revert SlippageB(amount1Out, amount1Min);
    }

    // ============================================================ Swap
    
    // slither-disable-next-line reentrancy-no-eth
    function swap(
        uint256 amountIn,
        uint256 amountOutMin,
        address tokenIn,
        address to,
        uint256 deadline
    )
        external
        nonReentrant
        ensure(deadline)
        returns (uint256 amountOut)
    {
        // slither-disable-next-line incorrect-equality
        if (amountIn == 0) revert InsufficientInputAmount();
        if (to == address(0) || to == address(token0) || to == address(token1)) revert InvalidRecipient();

        if (tokenIn != address(token0) && tokenIn != address(token1)) revert InvalidTokenIn(tokenIn);
        bool zeroForOne = tokenIn == address(token0);

        // 1. Calculate amountOut
        amountOut = _quoteSwap(zeroForOne, amountIn, amountOutMin);

        // 2. Transfer tokens
        IERC20(tokenIn).safeTransferFrom(msg.sender, address(this), amountIn);
        (zeroForOne ? token1 : token0).safeTransfer(to, amountOut);

        // 3. Verify K invariant & Sync
        _verifyKAndSync(zeroForOne, amountIn);

        // 4. Emit event
        _emitSwap(msg.sender, zeroForOne, amountIn, amountOut, to);
    }

    // ============================================================ Sync / Skim
    function sync() external nonReentrant {
        _update(token0.balanceOf(address(this)), token1.balanceOf(address(this)));
    }

    function skim(address to) external nonReentrant {
        // slither-disable-next-line incorrect-equality
        if (to == address(0)) revert InvalidRecipient();
        uint256 b0 = token0.balanceOf(address(this));
        uint256 b1 = token1.balanceOf(address(this));
        if (b0 > _reserve0) token0.safeTransfer(to, b0 - _reserve0);
        if (b1 > _reserve1) token1.safeTransfer(to, b1 - _reserve1);
    }

    // ============================================================ Internals
    
    function _quoteSwap(bool zeroForOne, uint256 amountIn, uint256 amountOutMin) private view returns (uint256 amountOut) {
        (uint256 reserveIn, uint256 reserveOut) = zeroForOne 
            ? (uint256(_reserve0), uint256(_reserve1)) 
            : (uint256(_reserve1), uint256(_reserve0));

        amountOut = getAmountOut(amountIn, reserveIn, reserveOut);
        if (amountOut < amountOutMin) revert InsufficientOutputAmount();
    }

    function _verifyKAndSync(bool zeroForOne, uint256 amountIn) private {
        uint256 b0 = token0.balanceOf(address(this));
        uint256 b1 = token1.balanceOf(address(this));
        
        uint256 amount0In = zeroForOne ? amountIn : 0;
        uint256 amount1In = zeroForOne ? 0 : amountIn;

        uint256 b0Adj = (b0 * FEE_DENOMINATOR) - (amount0In * (FEE_DENOMINATOR - FEE_NUMERATOR));
        uint256 b1Adj = (b1 * FEE_DENOMINATOR) - (amount1In * (FEE_DENOMINATOR - FEE_NUMERATOR));
        
        uint256 kAfter  = b0Adj * b1Adj;
        uint256 kBefore = uint256(_reserve0) * uint256(_reserve1) * (FEE_DENOMINATOR * FEE_DENOMINATOR);
        
        if (kAfter < kBefore) revert KInvariantViolated(kBefore, kAfter);

        _update(b0, b1);
    }

    function _emitSwap(address sender, bool zeroForOne, uint256 amountIn, uint256 amountOut, address to) private {
        if (zeroForOne) {
            emit Swap(sender, to, amountIn, 0, 0, amountOut);
        } else {
            emit Swap(sender, to, 0, amountIn, amountOut, 0);
        }
    }

    function _calcOptimal(
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min,
        uint112 r0,
        uint112 r1
    ) private pure returns (uint256 amount0, uint256 amount1) {
        // slither-disable-next-line incorrect-equality
        if (r0 == 0 && r1 == 0) {
            (amount0, amount1) = (amount0Desired, amount1Desired);
        } else {
            uint256 amount1Optimal = quote(amount0Desired, r0, r1);
            if (amount1Optimal <= amount1Desired) {
                if (amount1Optimal < amount1Min) revert SlippageB(amount1Optimal, amount1Min);
                (amount0, amount1) = (amount0Desired, amount1Optimal);
            } else {
                uint256 amount0Optimal = quote(amount1Desired, r1, r0);
                if (amount0Optimal < amount0Min) revert SlippageA(amount0Optimal, amount0Min);
                (amount0, amount1) = (amount0Optimal, amount1Desired);
            }
        }
    }

    function _mintLP(address to) private returns (uint256 liquidity) {
        (uint112 r0, uint112 r1, ) = getReserves();
        uint256 b0 = token0.balanceOf(address(this));
        uint256 b1 = token1.balanceOf(address(this));
        uint256 amount0 = b0 - r0;
        uint256 amount1 = b1 - r1;
        uint256 supply  = totalSupply();

        // slither-disable-next-line incorrect-equality
        if (supply == 0) {
            liquidity = _sqrt(amount0 * amount1);
            if (liquidity <= MINIMUM_LIQUIDITY) revert InsufficientLiquidityMinted();
            unchecked { liquidity -= MINIMUM_LIQUIDITY; }
            _mint(address(0xdead), MINIMUM_LIQUIDITY);
        } else {
            uint256 liq0 = (amount0 * supply) / r0;
            uint256 liq1 = (amount1 * supply) / r1;
            liquidity = liq0 < liq1 ? liq0 : liq1;
        }
        
        // slither-disable-next-line incorrect-equality
        if (liquidity == 0) revert InsufficientLiquidityMinted();

        _mint(to, liquidity);
        _update(b0, b1);

        emit Mint(msg.sender, to, amount0, amount1, liquidity);
    }

    function _burnLP(address to) private returns (uint256 amount0, uint256 amount1) {
        uint256 b0 = token0.balanceOf(address(this));
        uint256 b1 = token1.balanceOf(address(this));
        uint256 liquidity = balanceOf(address(this));
        uint256 supply    = totalSupply();

        amount0 = (liquidity * b0) / supply;
        amount1 = (liquidity * b1) / supply;
        
        // slither-disable-next-line incorrect-equality
        if (amount0 == 0 || amount1 == 0) revert InsufficientLiquidityBurned();

        _burn(address(this), liquidity);
        token0.safeTransfer(to, amount0);
        token1.safeTransfer(to, amount1);

        _update(token0.balanceOf(address(this)), token1.balanceOf(address(this)));

        emit Burn(msg.sender, to, amount0, amount1, liquidity);
    }

    function _update(uint256 balance0, uint256 balance1) private {
        if (balance0 > type(uint112).max || balance1 > type(uint112).max) {
            revert ReservesOverflow();
        }
        _reserve0           = uint112(balance0);
        _reserve1           = uint112(balance1);
        _blockTimestampLast = uint32(block.timestamp);
        emit Sync(_reserve0, _reserve1);
    }

    /// @dev Babylonian sqrt — Uniswap V2 reference implementation.
    function _sqrt(uint256 y) private pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        // slither-disable-next-line incorrect-equality
        } else if (y != 0) {
            z = 1;
        }
    }
}