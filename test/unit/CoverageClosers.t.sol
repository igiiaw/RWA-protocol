// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}          from "../helpers/BaseTest.sol";
import {GovernanceToken}   from "src/governance/GovernanceToken.sol";
import {RWATimelock}       from "src/governance/RWATimelock.sol";
import {PriceOracle}       from "src/oracle/PriceOracle.sol";
import {RewardDistributor} from "src/vault/RewardDistributor.sol";
import {MockAggregatorV3}  from "../mocks/MockAggregatorV3.sol";
import {MockERC20}         from "../mocks/MockERC20.sol";
import {IAccessControl}    from "@openzeppelin/contracts/access/IAccessControl.sol";

/// @notice Targeted coverage closers for the small files dragging the global
///         line-coverage total under 90%: GovernanceToken overrides,
///         RWATimelock min-delay guard, PriceOracle admin paths, and
///         RewardDistributor revert branches.
contract Coverage_Closers is BaseTest {
    function setUp() public { _deployCore(); }

    // ====================================================================
    //                       GovernanceToken
    // ====================================================================

    /// @dev Exercises the ERC20Votes/_update override via a real transfer
    ///      and the Nonces/ERC20Permit nonces() override via a direct read.
    function test_GovToken_TransferExercisesUpdateOverride() public {
        uint256 supplyBefore = gov.totalSupply();
        vm.prank(deployer);
        gov.transfer(alice, 1_000e18);
        assertEq(gov.balanceOf(alice), 1_000e18);
        assertEq(gov.totalSupply(), supplyBefore); // transfer, not mint
    }

    function test_GovToken_NoncesOverride() public view {
        // The nonces() override resolves the ERC20Permit/Nonces diamond.
        assertEq(gov.nonces(alice), 0);
    }

    function test_GovToken_RevertOnZeroRecipientConstructor() public {
        vm.expectRevert(GovernanceToken.ZeroAddress.selector);
        new GovernanceToken(address(0), 1_000e18);
    }

    function test_GovToken_RevertOnZeroSupplyConstructor() public {
        vm.expectRevert(GovernanceToken.ZeroSupply.selector);
        new GovernanceToken(deployer, 0);
    }

    function test_GovToken_DelegationCheckpointsViaUpdate() public {
        // Delegating then transferring moves checkpointed voting power,
        // which routes through the _update override.
        vm.prank(deployer);
        gov.transfer(alice, 5_000e18);
        vm.prank(alice);
        gov.delegate(alice);
        vm.roll(block.number + 1);
        assertEq(gov.getVotes(alice), 5_000e18);

        vm.prank(alice);
        gov.transfer(bob, 2_000e18);
        vm.roll(block.number + 1);
        assertEq(gov.getVotes(alice), 3_000e18);
    }

    // ====================================================================
    //                        RWATimelock
    // ====================================================================

    function test_Timelock_RevertWhenMinDelayTooShort() public {
        address[] memory empty = new address[](0);
        vm.expectRevert(abi.encodeWithSelector(
            RWATimelock.InvalidMinDelay.selector, uint256(1 days), uint256(2 days)
        ));
        new RWATimelock(1 days, empty, empty, deployer);
    }

    function test_Timelock_AcceptsExactlyMinDelay() public {
        address[] memory empty = new address[](0);
        RWATimelock tl = new RWATimelock(2 days, empty, empty, deployer);
        assertEq(tl.getMinDelay(), 2 days);
    }

    // ====================================================================
    //                        PriceOracle admin
    // ====================================================================

    function test_Oracle_RemoveFeed() public {
        MockERC20 tok = new MockERC20("T", "T", 18);
        MockAggregatorV3 feed = new MockAggregatorV3(18, "T/USD");
        feed.setAnswer(1e18);

        vm.prank(address(timelock));
        oracle.setFeed(address(tok), address(feed), 0);

        vm.prank(address(timelock));
        oracle.removeFeed(address(tok));

        // Now unconfigured again
        vm.expectRevert(abi.encodeWithSelector(
            PriceOracle.TokenNotConfigured.selector, address(tok)
        ));
        oracle.getPrice(address(tok));
    }

    function test_Oracle_RemoveFeed_RevertWhenNotConfigured() public {
        MockERC20 tok = new MockERC20("T", "T", 18);
        vm.expectRevert(abi.encodeWithSelector(
            PriceOracle.TokenNotConfigured.selector, address(tok)
        ));
        vm.prank(address(timelock));
        oracle.removeFeed(address(tok));
    }

    function test_Oracle_RemoveFeed_RevertWhenNotManager() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, oracle.FEED_MANAGER_ROLE()
        ));
        vm.prank(attacker);
        oracle.removeFeed(address(weth));
    }

    function test_Oracle_SetSequencerFeed() public {
        address newSeq = makeAddr("newSequencer");
        vm.prank(address(timelock));
        oracle.setSequencerFeed(newSeq);
        assertEq(address(oracle.sequencerUptimeFeed()), newSeq);
    }

    function test_Oracle_SetSequencerFeed_RevertWhenNotAdmin() public {
        vm.expectRevert(abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector,
            attacker, oracle.DEFAULT_ADMIN_ROLE()
        ));
        vm.prank(attacker);
        oracle.setSequencerFeed(address(0));
    }

    function test_Oracle_SetFeed_RevertOnZeroToken() public {
        MockAggregatorV3 feed = new MockAggregatorV3(18, "x");
        vm.expectRevert(PriceOracle.ZeroAddress.selector);
        vm.prank(address(timelock));
        oracle.setFeed(address(0), address(feed), 0);
    }

    function test_Oracle_SetFeed_RevertOnStalenessTooLarge() public {
        MockERC20 tok = new MockERC20("T", "T", 18);
        MockAggregatorV3 feed = new MockAggregatorV3(18, "x");
        vm.expectRevert(abi.encodeWithSelector(
            PriceOracle.StalenessOutOfRange.selector, uint256(2 days), uint256(1 days)
        ));
        vm.prank(address(timelock));
        oracle.setFeed(address(tok), address(feed), uint64(2 days));
    }

    function test_Oracle_Constructor_RevertOnZeroAdmin() public {
        vm.expectRevert(PriceOracle.ZeroAddress.selector);
        new PriceOracle(address(0), address(0));
    }

    // ====================================================================
    //                      RewardDistributor reverts
    // ====================================================================

    function _funderSetup() internal {
        _mintRWAToAlice(100_000e18);
        bytes32 funderRole = distributor.FUNDER_ROLE();
        vm.prank(address(timelock));
        distributor.grantRole(funderRole, alice);
        vm.prank(alice);
        rwa.approve(address(distributor), type(uint256).max);
    }

    function test_Distributor_Fund_RevertOnZeroAmount() public {
        _funderSetup();
        vm.expectRevert(RewardDistributor.ZeroAmount.selector);
        vm.prank(alice);
        distributor.fund(0);
    }

    function test_Distributor_StartEpoch_RevertOnZeroAmount() public {
        vm.expectRevert(RewardDistributor.ZeroAmount.selector);
        vm.prank(address(timelock));
        distributor.startEpoch(0, 1_000);
    }

    function test_Distributor_StartEpoch_RevertOnZeroDuration() public {
        _funderSetup();
        vm.prank(alice);
        distributor.fund(1_000e18);
        vm.expectRevert(RewardDistributor.ZeroDuration.selector);
        vm.prank(address(timelock));
        distributor.startEpoch(1_000e18, 0);
    }

    function test_Distributor_StartEpoch_RevertWhenExceedsReserve() public {
        _funderSetup();
        vm.prank(alice);
        distributor.fund(1_000e18);
        vm.expectRevert(abi.encodeWithSelector(
            RewardDistributor.InsufficientBalance.selector, 2_000e18, 1_000e18
        ));
        vm.prank(address(timelock));
        distributor.startEpoch(2_000e18, 1_000);
    }

    function test_Distributor_RecoverUnstreamed_RevertOnZeroTo() public {
        _funderSetup();
        vm.prank(alice);
        distributor.fund(1_000e18);
        vm.expectRevert(RewardDistributor.ZeroAddress.selector);
        vm.prank(address(timelock));
        distributor.recoverUnstreamed(address(0), 100e18);
    }

    function test_Distributor_RecoverUnstreamed_RevertOnZeroAmount() public {
        _funderSetup();
        vm.prank(alice);
        distributor.fund(1_000e18);
        vm.expectRevert(RewardDistributor.ZeroAmount.selector);
        vm.prank(address(timelock));
        distributor.recoverUnstreamed(bob, 0);
    }

    function test_Distributor_RecoverUnstreamed_Success() public {
        _funderSetup();
        vm.prank(alice);
        distributor.fund(1_000e18);
        uint256 bobBefore = rwa.balanceOf(bob);
        vm.prank(address(timelock));
        distributor.recoverUnstreamed(bob, 400e18);
        assertEq(rwa.balanceOf(bob), bobBefore + 400e18);
        assertEq(distributor.unstreamedReserve(), 600e18);
    }

    function test_Distributor_Constructor_RevertOnZeroAddresses() public {
        vm.expectRevert(RewardDistributor.ZeroAddress.selector);
        new RewardDistributor(address(0), address(vault), address(timelock));
    }
}
