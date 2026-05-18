// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {AssetFactory} from "src/factory/AssetFactory.sol";
import {RWAToken}     from "src/tokens/RWAToken.sol";

/// @notice Covers AssetFactory branches the primary suite missed: constructor
///         zero-address reverts, AlreadyDeployed on the Solidity path, the
///         predict helper, allAssetsLength accounting, and access control on
///         every deploy path.
contract AssetFactory_Branches is BaseTest {
    bytes internal initData;

    function setUp() public {
        _deployCore();
        initData = abi.encodeCall(
            RWAToken.initialize,
            (
                "RWA Plat", "rwaPLAT",
                address(timelock), issuer1, address(timelock), address(timelock),
                address(porFeed), address(license), DEFAULT_STALE
            )
        );
    }

    // ----- constructor -----
    function test_Constructor_RevertOnZeroImplementation() public {
        vm.expectRevert(AssetFactory.ZeroAddress.selector);
        new AssetFactory(address(0), address(timelock));
    }

    function test_Constructor_RevertOnZeroAdmin() public {
        vm.expectRevert(AssetFactory.ZeroAddress.selector);
        new AssetFactory(address(rwaImpl), address(0));
    }

    // ----- predict helper -----
    function test_PredictYulAddress_MatchesDeploySolidityNot() public {
        bytes32 salt = bytes32(uint256(0xCAFE));
        address predicted = factory.predictYulAddress(salt, initData);
        vm.prank(address(timelock));
        address actual = factory.deployYul(salt, initData);
        assertEq(predicted, actual);
    }

    function test_PredictYulAddress_DiffersBySalt() public view {
        address a = factory.predictYulAddress(bytes32(uint256(1)), initData);
        address b = factory.predictYulAddress(bytes32(uint256(2)), initData);
        assertTrue(a != b, "different salts must predict different addresses");
    }

    // ----- AlreadyDeployed on the Solidity path -----
    function test_DeploySolidity_RevertOnDuplicateSalt() public {
        bytes32 salt = bytes32(uint256(0xD00D));
        vm.prank(address(timelock));
        address first = factory.deploySolidity(salt, initData);

        vm.expectRevert(abi.encodeWithSelector(
            AssetFactory.AlreadyDeployed.selector, salt, first
        ));
        vm.prank(address(timelock));
        factory.deploySolidity(salt, initData);
    }

    // ----- AlreadyDeployed on the clone path -----
    function test_DeployClone_RevertOnDuplicateSalt() public {
        bytes32 salt = bytes32(uint256(0xC10E));
        vm.prank(address(timelock));
        address first = factory.deployClone(salt);

        vm.expectRevert(abi.encodeWithSelector(
            AssetFactory.AlreadyDeployed.selector, salt, first
        ));
        vm.prank(address(timelock));
        factory.deployClone(salt);
    }

    // ----- access control on each path -----
    function test_DeploySolidity_RevertWhenNotDeployer() public {
        vm.expectRevert();
        vm.prank(attacker);
        factory.deploySolidity(bytes32(uint256(1)), initData);
    }

    function test_DeployClone_RevertWhenNotDeployer() public {
        vm.expectRevert();
        vm.prank(attacker);
        factory.deployClone(bytes32(uint256(1)));
    }

    function test_DeployYul_RevertWhenNotDeployer() public {
        vm.expectRevert();
        vm.prank(attacker);
        factory.deployYul(bytes32(uint256(1)), initData);
    }

    // ----- allAssets accounting across mixed paths -----
    function test_AllAssetsLength_TracksEveryPath() public {
        assertEq(factory.allAssetsLength(), 0);

        vm.startPrank(address(timelock));
        factory.deployYul(bytes32(uint256(1)), initData);
        factory.deploySolidity(bytes32(uint256(2)), initData);
        factory.deployClone(bytes32(uint256(3)));
        factory.deployCreate(initData);
        vm.stopPrank();

        assertEq(factory.allAssetsLength(), 4);
        // Index mappings are path-specific
        assertTrue(factory.deploymentBySalt(bytes32(uint256(1))) != address(0));
        assertTrue(factory.deploymentBySalt(bytes32(uint256(2))) != address(0));
        assertTrue(factory.deploymentBySalt(bytes32(uint256(3))) != address(0));
        assertTrue(factory.deploymentByCreateIndex(0)            != address(0));
    }

    function test_AllAssets_IndexableAfterDeploy() public {
        vm.prank(address(timelock));
        address proxy = factory.deployYul(bytes32(uint256(7)), initData);
        assertEq(factory.allAssets(0), proxy);
    }
}
