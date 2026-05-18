// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import {RWAToken} from "src/tokens/RWAToken.sol";
import {IssuerLicenseNFT} from "src/tokens/IssuerLicenseNFT.sol";
import {PriceOracle} from "src/oracle/PriceOracle.sol";
import {RWAmmPool} from "src/amm/RWAmmPool.sol";
import {RWAVault} from "src/vault/RWAVault.sol";
import {RewardDistributor} from "src/vault/RewardDistributor.sol";
import {GovernanceToken} from "src/governance/GovernanceToken.sol";
import {RWATimelock} from "src/governance/RWATimelock.sol";
import {RWAGovernor} from "src/governance/RWAGovernor.sol";
import {AssetFactory} from "src/factory/AssetFactory.sol";

import {MockAggregatorV3} from "test/mocks/MockAggregatorV3.sol";
import {MockSequencerFeed} from "test/mocks/MockSequencerFeed.sol";
import {MockERC20} from "test/mocks/MockERC20.sol";

/// @notice Idempotent, parameterized deployment script for local Anvil and L2 testnets.
///
/// Supported by default:
///   - Anvil / local: 31337 or 1337
///   - Arbitrum Sepolia: 421614
///
/// Required for L2:
///   - DEPLOYER_PRIVATE_KEY or --private-key passed to forge script
///   - ARBITRUM_SEPOLIA_RPC_URL when using the foundry.toml alias
///
/// Optional env vars:
///   - RWA_ADMIN, RWA_ISSUER
///   - EXISTING_GOV_TOKEN, EXISTING_TIMELOCK, EXISTING_GOVERNOR
///   - EXISTING_PRICE_ORACLE, EXISTING_LICENSE_NFT
///   - EXISTING_RWA_IMPL, EXISTING_RWA_PROXY, EXISTING_ASSET_FACTORY
///   - EXISTING_WETH, EXISTING_AMM_POOL, EXISTING_VAULT, EXISTING_DISTRIBUTOR
///   - POR_FEED, SEQUENCER_UPTIME_FEED, ETH_USD_FEED
///   - ALLOW_UNSUPPORTED_CHAIN=true for another testnet
///   - ALLOW_ZERO_SEQUENCER_FEED=true to bypass L2 sequencer check
///
/// Example L2 deploy + verify:
///   forge script script/Deploy.s.sol \
///     --rpc-url arbitrum_sepolia \
///     --private-key $DEPLOYER_PRIVATE_KEY \
///     --broadcast --verify --etherscan-api-key $ARBISCAN_API_KEY --chain 421614 -vvvv
contract Deploy is Script {
    uint256 private constant ANVIL_CHAIN_ID = 31337;
    uint256 private constant HARDHAT_CHAIN_ID = 1337;
    uint256 private constant ARBITRUM_SEPOLIA_CHAIN_ID = 421614;

    address private constant DEFAULT_ANVIL_DEPLOYER = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address private constant DEFAULT_ANVIL_ISSUER = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;

    uint256 private constant INITIAL_GOV_SUPPLY = 100_000_000e18;
    uint256 private constant POR_INITIAL = 1_000_000e18;
    uint256 private constant ETH_USD_INITIAL = 3_000e8;
    uint256 private constant DEFAULT_STALE = 3_600;

    struct Deployment {
        GovernanceToken gov;
        RWATimelock timelock;
        RWAGovernor governor;
        PriceOracle oracle;
        IssuerLicenseNFT license;
        RWAToken rwaImpl;
        RWAToken rwa;
        AssetFactory factory;
        MockERC20 weth;
        RWAmmPool pool;
        RWAVault vault;
        RewardDistributor distributor;
        address porFeed;
        address sequencerFeed;
        address ethUsdFeed;
    }

    function run() external {
        uint256 chainId = block.chainid;
        uint256 startBlock = block.number;
        _checkChain(chainId);

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        address admin = vm.envOr("RWA_ADMIN", deployer);
        address issuer = vm.envOr("RWA_ISSUER", deployer);

        vm.startBroadcast(deployerPrivateKey);

        Deployment memory d;

        d.gov = GovernanceToken(_existingOrDeployGovernanceToken(admin));
        d.timelock = RWATimelock(payable(_existingOrDeployTimelock(admin)));
        d.governor = RWAGovernor(payable(_existingOrDeployGovernor(address(d.gov), address(d.timelock))));

        _grantIfMissing(d.timelock, d.timelock.PROPOSER_ROLE(), address(d.governor));
        _grantIfMissing(d.timelock, d.timelock.CANCELLER_ROLE(), address(d.governor));

        d.sequencerFeed = _existingOrDeploySequencerFeed(_isLocal(chainId));
        d.porFeed = _existingOrDeployPorFeed(_isLocal(chainId));
        d.ethUsdFeed = _existingOrDeployEthUsdFeed(_isLocal(chainId));

        d.oracle = PriceOracle(_existingOrDeployOracle(admin, d.sequencerFeed));
        d.license = IssuerLicenseNFT(_existingOrDeployLicense(admin));
        d.rwaImpl = RWAToken(_existingOrDeployRwaImplementation());
        d.rwa = RWAToken(_existingOrDeployRwaProxy(address(d.rwaImpl), admin, issuer, d.porFeed, address(d.license)));
        d.factory = AssetFactory(_existingOrDeployAssetFactory(address(d.rwaImpl), admin));
        d.weth = MockERC20(_existingOrDeployWeth(_isLocal(chainId)));
        d.pool = RWAmmPool(_existingOrDeployPool(address(d.rwa), address(d.weth)));
        d.vault = RWAVault(_existingOrDeployVault(address(d.rwa), admin));
        d.distributor = RewardDistributor(_existingOrDeployDistributor(address(d.rwa), address(d.vault), admin));

        if (d.license.issuerToTokenId(issuer) == 0) {
            d.license.issueLicense(issuer, "L2-TESTNET", uint64(block.timestamp + 365 days));
        }
        _grantIfMissing(d.vault, d.vault.DISTRIBUTOR_ROLE(), address(d.distributor));
        _setOracleFeedIfPossible(d.oracle, address(d.weth), d.ethUsdFeed, admin);

        vm.stopBroadcast();

        _printDeployment(chainId, startBlock, admin, issuer, d);
    }

    function _checkChain(uint256 chainId) private view {
        bool allowUnsupported = vm.envOr("ALLOW_UNSUPPORTED_CHAIN", false);
        bool supported = _isLocal(chainId) || chainId == ARBITRUM_SEPOLIA_CHAIN_ID;
        require(supported || allowUnsupported, "Deploy: unsupported chainid");
    }

    function _isLocal(uint256 chainId) private pure returns (bool) {
        return chainId == ANVIL_CHAIN_ID || chainId == HARDHAT_CHAIN_ID;
    }

    function _envAddress(string memory key) private view returns (address) {
        return vm.envOr(key, address(0));
    }

    function _requireContract(address target, string memory label) private view returns (address) {
        require(target != address(0), string.concat(label, ": zero address"));
        require(target.code.length > 0, string.concat(label, ": no code at address"));
        return target;
    }

    function _existingOrDeployGovernanceToken(address admin) private returns (address) {
        address existing = _envAddress("EXISTING_GOV_TOKEN");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_GOV_TOKEN");
        return address(new GovernanceToken(admin, INITIAL_GOV_SUPPLY));
    }

    function _existingOrDeployTimelock(address admin) private returns (address) {
        address existing = _envAddress("EXISTING_TIMELOCK");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_TIMELOCK");
        address[] memory empty = new address[](0);
        address[] memory openExec = new address[](1);
        openExec[0] = address(0);
        return address(new RWATimelock(2 days, empty, openExec, admin));
    }

    function _existingOrDeployGovernor(address gov, address timelock) private returns (address) {
        address existing = _envAddress("EXISTING_GOVERNOR");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_GOVERNOR");
        return address(new RWAGovernor(GovernanceToken(gov), RWATimelock(payable(timelock))));
    }

    function _existingOrDeploySequencerFeed(bool local) private returns (address) {
        bool isArbitrumSepolia = block.chainid == ARBITRUM_SEPOLIA_CHAIN_ID;
        bool allowZero = vm.envOr("ALLOW_ZERO_SEQUENCER_FEED", false) || isArbitrumSepolia;

        address existing = _envAddress("SEQUENCER_UPTIME_FEED");
        
        if (existing != address(0)) {
            return _requireContract(existing, "SEQUENCER_UPTIME_FEED");
        }

        if (allowZero) {
            return address(0);
        }

        require(local, "Deploy: set SEQUENCER_UPTIME_FEED for L2");
        MockSequencerFeed feed = new MockSequencerFeed();
        feed.setUp(true);
        return address(feed);
    }

    function _existingOrDeployPorFeed(bool local) private returns (address) {
        address existing = _envAddress("POR_FEED");
        if (existing != address(0)) return _requireContract(existing, "POR_FEED");
        require(local, "Deploy: set POR_FEED for L2");
        MockAggregatorV3 feed = new MockAggregatorV3(18, "RWA PoR");
        feed.setAnswer(int256(POR_INITIAL));
        return address(feed);
    }

    function _existingOrDeployEthUsdFeed(bool local) private returns (address) {
        address existing = _envAddress("ETH_USD_FEED");
        if (existing != address(0)) return _requireContract(existing, "ETH_USD_FEED");
        require(local, "Deploy: set ETH_USD_FEED for L2");
        MockAggregatorV3 feed = new MockAggregatorV3(8, "ETH/USD");
        feed.setAnswer(int256(ETH_USD_INITIAL));
        return address(feed);
    }

    function _existingOrDeployOracle(address admin, address sequencerFeed) private returns (address) {
        address existing = _envAddress("EXISTING_PRICE_ORACLE");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_PRICE_ORACLE");
        return address(new PriceOracle(admin, sequencerFeed));
    }

    function _existingOrDeployLicense(address admin) private returns (address) {
        address existing = _envAddress("EXISTING_LICENSE_NFT");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_LICENSE_NFT");
        return address(new IssuerLicenseNFT(admin));
    }

    function _existingOrDeployRwaImplementation() private returns (address) {
        address existing = _envAddress("EXISTING_RWA_IMPL");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_RWA_IMPL");
        return address(new RWAToken());
    }

    function _existingOrDeployRwaProxy(
        address implementation,
        address admin,
        address issuer,
        address porFeed,
        address license
    ) private returns (address) {
        address existing = _envAddress("EXISTING_RWA_PROXY");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_RWA_PROXY");

        bytes memory initData = abi.encodeCall(
            RWAToken.initialize,
            (
                "RWA Gold",
                "rwaGOLD",
                admin,
                issuer,
                admin,
                admin,
                porFeed,
                license,
                DEFAULT_STALE
            )
        );
        return address(new ERC1967Proxy(implementation, initData));
    }

    function _existingOrDeployAssetFactory(address implementation, address admin) private returns (address) {
        address existing = _envAddress("EXISTING_ASSET_FACTORY");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_ASSET_FACTORY");
        return address(new AssetFactory(implementation, admin));
    }

    function _existingOrDeployWeth(bool local) private returns (address) {
        address existing = _envAddress("EXISTING_WETH");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_WETH");
        require(local, "Deploy: set EXISTING_WETH for L2");
        return address(new MockERC20("Wrapped Ether", "WETH", 18));
    }

    function _existingOrDeployPool(address rwa, address weth) private returns (address) {
        address existing = _envAddress("EXISTING_AMM_POOL");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_AMM_POOL");
        return address(new RWAmmPool(rwa, weth));
    }

    function _existingOrDeployVault(address rwa, address admin) private returns (address) {
        address existing = _envAddress("EXISTING_VAULT");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_VAULT");
        return address(new RWAVault(RWAToken(rwa), admin));
    }

    function _existingOrDeployDistributor(address rwa, address vault, address admin) private returns (address) {
        address existing = _envAddress("EXISTING_DISTRIBUTOR");
        if (existing != address(0)) return _requireContract(existing, "EXISTING_DISTRIBUTOR");
        return address(new RewardDistributor(rwa, vault, admin));
    }

    function _grantIfMissing(RWATimelock timelock, bytes32 role, address account) private {
        if (!timelock.hasRole(role, account)) {
            timelock.grantRole(role, account);
        }
    }

    function _grantIfMissing(RWAVault vault, bytes32 role, address account) private {
        if (!vault.hasRole(role, account)) {
            vault.grantRole(role, account);
        }
    }

    function _setOracleFeedIfPossible(PriceOracle oracle, address token, address feed, address admin) private {
        if (oracle.hasRole(oracle.FEED_MANAGER_ROLE(), admin)) {
            oracle.setFeed(token, feed, 0);
        }
    }

    function _printDeployment(
        uint256 chainId,
        uint256 startBlock,
        address admin,
        address issuer,
        Deployment memory d
    ) private view {
        console2.log("==========================================");
        console2.log(" RWA PROTOCOL DEPLOYED / REUSED");
        console2.log("==========================================");
        console2.log("Chain ID           :", chainId);
        console2.log("Start block        :", startBlock);
        console2.log("GovernanceToken    :", address(d.gov));
        console2.log("Timelock           :", address(d.timelock));
        console2.log("Governor           :", address(d.governor));
        console2.log("PriceOracle        :", address(d.oracle));
        console2.log("IssuerLicenseNFT   :", address(d.license));
        console2.log("RWAToken (proxy)   :", address(d.rwa));
        console2.log("RWAToken (impl)    :", address(d.rwaImpl));
        console2.log("AssetFactory       :", address(d.factory));
        console2.log("WETH / pair token  :", address(d.weth));
        console2.log("RWAmmPool          :", address(d.pool));
        console2.log("RWAVault           :", address(d.vault));
        console2.log("RewardDistributor  :", address(d.distributor));
        console2.log("PoRFeed            :", d.porFeed);
        console2.log("SequencerFeed      :", d.sequencerFeed);
        console2.log("EthUsdFeed         :", d.ethUsdFeed);
        console2.log("==========================================");
        console2.log("Admin              :", admin);
        console2.log("Issuer             :", issuer);
        console2.log("==========================================");
        console2.log("Subgraph values:");
        console2.log("  RWAGovernor address:", address(d.governor));
        console2.log("  RWAVault address   :", address(d.vault));
        console2.log("  RWAmmPool address  :", address(d.pool));
        console2.log("  startBlock         :", startBlock);
        console2.log("==========================================");
    }
}