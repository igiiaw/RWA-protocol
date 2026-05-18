// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1967Proxy}    from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {AccessControl}   from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title  AssetFactory
/// @notice Deploys per-asset RWAToken proxies. Provides three deterministic-deploy
///         primitives for benchmarking:
///           1. deployYul       — raw create2 opcode, address predicted via inline keccak
///           2. deploySolidity  — `new ERC1967Proxy{salt:}(impl, initData)`
///           3. deployClone     — EIP-1167 minimal proxy (comparison-only; non-upgradeable)
contract AssetFactory is AccessControl, ReentrancyGuard {
    bytes32 public constant DEPLOYER_ROLE = keccak256("DEPLOYER_ROLE");

    address public immutable implementation;

    address[] public allAssets;
    mapping(bytes32 => address) public deploymentBySalt;

    // CREATE path is nonce-based (non-deterministic), so it is tracked by an
    // incrementing index rather than a salt.
    uint256 public createDeploymentCount;
    mapping(uint256 => address) public deploymentByCreateIndex;

    error ZeroAddress();
    error AlreadyDeployed(bytes32 salt, address existing);
    error CreationFailed();
    error PredictionMismatch(address predicted, address actual);

    event AssetDeployed(
        bytes32 indexed salt,
        address indexed proxy,
        string  method,
        bytes   initData
    );

    constructor(address implementation_, address admin) {
        if (implementation_ == address(0) || admin == address(0)) revert ZeroAddress();
        implementation = implementation_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(DEPLOYER_ROLE,      admin);
    }

    // ==========================================================================
    //                             Path 1: Yul
    // ==========================================================================
    
    // slither-disable-next-line reentrancy-no-eth
    function deployYul(bytes32 salt, bytes calldata initData)
        external
        nonReentrant
        onlyRole(DEPLOYER_ROLE)
        returns (address proxy)
    {
        if (deploymentBySalt[salt] != address(0)) {
            revert AlreadyDeployed(salt, deploymentBySalt[salt]);
        }

        bytes memory initCode = abi.encodePacked(
            type(ERC1967Proxy).creationCode,
            abi.encode(implementation, initData)
        );
        address predicted = computeAddressYul(salt, keccak256(initCode));

        assembly {
            // create2(value, offset, size, salt)
            proxy := create2(0, add(initCode, 0x20), mload(initCode), salt)
            if iszero(proxy) {
                let size := returndatasize()
                returndatacopy(0, 0, size)
                revert(0, size)
            }
        }

        if (proxy != predicted) revert PredictionMismatch(predicted, proxy);

        deploymentBySalt[salt] = proxy;
        allAssets.push(proxy);
        emit AssetDeployed(salt, proxy, "yul", initData);
    }

    /// @notice Compute the CREATE2 address for a given salt + initCode hash, in pure assembly.
    /// @dev    keccak256(0xff ++ deployer ++ salt ++ keccak256(initCode))[12:]
    function computeAddressYul(bytes32 salt, bytes32 initCodeHash)
        public
        view
        returns (address predicted)
    {
        assembly {
            let ptr := mload(0x40)
            mstore8(0x00, 0xff)
            mstore(0x01, shl(96, address()))
            mstore(0x15, salt)
            mstore(0x35, initCodeHash)
            let hash := keccak256(0x00, 0x55)
            predicted := and(hash, 0xffffffffffffffffffffffffffffffffffffffff)
            mstore(0x40, ptr)
        }
    }

    // ==========================================================================
    //                  Path 1b: Plain CREATE (nonce-based)
    // ==========================================================================
    /// @notice Deploys a proxy via the raw CREATE opcode. Unlike CREATE2 the
    ///         resulting address is NOT deterministic — it depends on this
    ///         factory's nonce — so deployments are tracked by an incrementing
    ///         index rather than a salt. Provided to satisfy the requirement
    ///         that the factory exercise BOTH CREATE and CREATE2.
    
    // slither-disable-next-line reentrancy-no-eth
    function deployCreate(bytes calldata initData)
        external
        nonReentrant
        onlyRole(DEPLOYER_ROLE)
        returns (address proxy)
    {
        bytes memory initCode = abi.encodePacked(
            type(ERC1967Proxy).creationCode,
            abi.encode(implementation, initData)
        );

        assembly {
            // create(value, offset, size) — nonce-based, no salt
            proxy := create(0, add(initCode, 0x20), mload(initCode))
            if iszero(proxy) {
                let size := returndatasize()
                returndatacopy(0, 0, size)
                revert(0, size)
            }
        }

        uint256 idx = createDeploymentCount;
        deploymentByCreateIndex[idx] = proxy;
        unchecked { createDeploymentCount = idx + 1; }
        allAssets.push(proxy);
        emit AssetDeployed(bytes32(idx), proxy, "create", initData);
    }

    // ==========================================================================
    //                             Path 2: Pure Solidity
    // ==========================================================================
    
    // slither-disable-next-line reentrancy-no-eth
    function deploySolidity(bytes32 salt, bytes calldata initData)
        external
        nonReentrant
        onlyRole(DEPLOYER_ROLE)
        returns (address proxy)
    {
        if (deploymentBySalt[salt] != address(0)) {
            revert AlreadyDeployed(salt, deploymentBySalt[salt]);
        }
        proxy = address(new ERC1967Proxy{salt: salt}(implementation, initData));
        deploymentBySalt[salt] = proxy;
        allAssets.push(proxy);
        emit AssetDeployed(salt, proxy, "solidity", initData);
    }

    // ==========================================================================
    //                       Path 3: EIP-1167 Minimal Proxy
    //                       (comparison-only; non-upgradeable)
    // ==========================================================================
    
    // slither-disable-next-line reentrancy-no-eth
    function deployClone(bytes32 salt) external nonReentrant onlyRole(DEPLOYER_ROLE) returns (address proxy) {
        if (deploymentBySalt[salt] != address(0)) {
            revert AlreadyDeployed(salt, deploymentBySalt[salt]);
        }
        address impl = implementation;
        assembly {
            let ptr := mload(0x40)
            mstore(ptr, 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000000000000000000000)
            mstore(add(ptr, 0x14), shl(96, impl))
            mstore(add(ptr, 0x28), 0x5af43d82803e903d91602b57fd5bf30000000000000000000000000000000000)
            proxy := create2(0, ptr, 0x37, salt)
            if iszero(proxy) {
                let size := returndatasize()
                returndatacopy(0, 0, size)
                revert(0, size)
            }
        }
        deploymentBySalt[salt] = proxy;
        allAssets.push(proxy);
        emit AssetDeployed(salt, proxy, "clone", "");
    }

    function allAssetsLength() external view returns (uint256) {
        return allAssets.length;
    }

    function predictYulAddress(bytes32 salt, bytes calldata initData)
        external
        view
        returns (address)
    {
        bytes memory initCode = abi.encodePacked(
            type(ERC1967Proxy).creationCode,
            abi.encode(implementation, initData)
        );
        return computeAddressYul(salt, keccak256(initCode));
    }
}