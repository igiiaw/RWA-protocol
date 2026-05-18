// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {AssetFactory} from "src/factory/AssetFactory.sol";
import {RWAToken}     from "src/tokens/RWAToken.sol";

contract AssetFactory_Unit is BaseTest {
    bytes internal initData;

    function setUp() public {
        _deployCore();
        initData = abi.encodeCall(
            RWAToken.initialize,
            (
                "RWA Silver",
                "rwaSILV",
                address(timelock),
                issuer1,
                address(timelock),
                address(timelock),
                address(porFeed),
                address(license),
                DEFAULT_STALE
            )
        );
    }

    // ----- Yul deploy path -----
    function test_DeployYul_Success() public {
        bytes32 salt = bytes32(uint256(0x1234));
        vm.prank(address(timelock));
        address proxy = factory.deployYul(salt, initData);
        assertTrue(proxy != address(0));
        assertEq(factory.deploymentBySalt(salt), proxy);
        assertEq(factory.allAssetsLength(), 1);

        RWAToken deployed = RWAToken(proxy);
        assertEq(deployed.name(), "RWA Silver");
        assertEq(deployed.symbol(), "rwaSILV");
    }

    function test_DeployYul_AddressMatchesPrediction() public {
        bytes32 salt = bytes32(uint256(0xABCD));
        address predicted = factory.predictYulAddress(salt, initData);
        vm.prank(address(timelock));
        address actual = factory.deployYul(salt, initData);
        assertEq(predicted, actual, "CREATE2 address prediction must match deployment");
    }

    function test_DeployYul_RevertOnDuplicateSalt() public {
        bytes32 salt = bytes32(uint256(0x4242));
        vm.prank(address(timelock));
        address first = factory.deployYul(salt, initData);

        vm.expectRevert(abi.encodeWithSelector(
            AssetFactory.AlreadyDeployed.selector, salt, first
        ));
        vm.prank(address(timelock));
        factory.deployYul(salt, initData);
    }

    // ----- Pure Solidity deploy path -----
    function test_DeploySolidity_Success() public {
        bytes32 salt = bytes32(uint256(0x9999));
        vm.prank(address(timelock));
        address proxy = factory.deploySolidity(salt, initData);
        assertTrue(proxy != address(0));
        assertEq(factory.deploymentBySalt(salt), proxy);

        RWAToken deployed = RWAToken(proxy);
        assertEq(deployed.name(), "RWA Silver");
    }

    // ----- Plain CREATE path (nonce-based) -----
    function test_DeployCreate_Success() public {
        vm.prank(address(timelock));
        address proxy = factory.deployCreate(initData);
        assertTrue(proxy != address(0));
        assertEq(factory.deploymentByCreateIndex(0), proxy);
        assertEq(factory.createDeploymentCount(), 1);

        RWAToken deployed = RWAToken(proxy);
        assertEq(deployed.name(), "RWA Silver");
        assertEq(deployed.symbol(), "rwaSILV");
    }

    function test_DeployCreate_IncrementsIndex() public {
        vm.startPrank(address(timelock));
        address first  = factory.deployCreate(initData);
        address second = factory.deployCreate(initData);
        vm.stopPrank();

        // CREATE is nonce-based: two deployments → two distinct addresses
        assertTrue(first != second);
        assertEq(factory.deploymentByCreateIndex(0), first);
        assertEq(factory.deploymentByCreateIndex(1), second);
        assertEq(factory.createDeploymentCount(), 2);
    }

    function test_DeployCreate_RevertWhenNotDeployer() public {
        vm.expectRevert();
        vm.prank(attacker);
        factory.deployCreate(initData);
    }

    // ----- EIP-1167 clone path -----
    function test_DeployClone_Success() public {
        bytes32 salt = bytes32(uint256(0x7777));
        vm.prank(address(timelock));
        address clone = factory.deployClone(salt);
        assertTrue(clone != address(0));
        assertEq(factory.deploymentBySalt(salt), clone);

        // EIP-1167 clones are exactly 45 bytes
        uint256 size;
        assembly { size := extcodesize(clone) }
        assertEq(size, 45, "EIP-1167 clones are exactly 45 bytes");
    }

    /// @notice The clone has no storage of its own; calls forward via delegatecall.
    /// @dev    This test deliberately demonstrates why EIP-1167 clones are
    ///         UNSAFE for upgradeable contracts. Although the implementation
    ///         called `_disableInitializers()` in its constructor, that write
    ///         landed in the IMPL'S storage. Each fresh clone has its own
    ///         independent storage at the same Initializable slot, starting
    ///         at zero — so the clone CAN be initialized by anyone who calls
    ///         first. This front-running risk is exactly why the production
    ///         paths use ERC-1967 with atomic constructor-time initialization
    ///         via `deployYul` / `deploySolidity`. The clone path is retained
    ///         only as a gas/codesize benchmark.
    function test_DeployClone_DelegatecallsImplementation() public {
        bytes32 salt = bytes32(uint256(0xBEEF));
        vm.prank(address(timelock));
        address clone = factory.deployClone(salt);

        // Initializing the clone succeeds — the impl's _disableInitializers
        // bit lives in the IMPL's storage, not the clone's.
        RWAToken(clone).initialize(
            "Clone Asset", "rwaCLONE",
            address(timelock), issuer1, address(timelock), address(timelock),
            address(porFeed), address(license), DEFAULT_STALE
        );

        // Confirm the call delegated correctly: state we wrote via the proxy
        // is now readable through the proxy, which only works if the clone
        // forwards code execution to the implementation.
        assertEq(RWAToken(clone).name(),   "Clone Asset");
        assertEq(RWAToken(clone).symbol(), "rwaCLONE");
        assertTrue(RWAToken(clone).hasRole(RWAToken(clone).MINTER_ROLE(), issuer1));
    }
}
