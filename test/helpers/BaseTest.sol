// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test}         from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import {RWAToken}             from "src/tokens/RWAToken.sol";
import {IssuerLicenseNFT}     from "src/tokens/IssuerLicenseNFT.sol";
import {PriceOracle}          from "src/oracle/PriceOracle.sol";
import {RWAmmPool}            from "src/amm/RWAmmPool.sol";
import {RWAVault}             from "src/vault/RWAVault.sol";
import {RewardDistributor}    from "src/vault/RewardDistributor.sol";
import {GovernanceToken}      from "src/governance/GovernanceToken.sol";
import {RWATimelock}          from "src/governance/RWATimelock.sol";
import {RWAGovernor}          from "src/governance/RWAGovernor.sol";
import {AssetFactory}         from "src/factory/AssetFactory.sol";

import {MockAggregatorV3}  from "../mocks/MockAggregatorV3.sol";
import {MockSequencerFeed} from "../mocks/MockSequencerFeed.sol";
import {MockERC20}         from "../mocks/MockERC20.sol";
import {MockUSDC}          from "../mocks/MockUSDC.sol";

abstract contract BaseTest is Test {
    // ---------- Actors ----------
    address internal deployer = makeAddr("deployer");
    address internal alice    = makeAddr("alice");
    address internal bob      = makeAddr("bob");
    address internal carol    = makeAddr("carol");
    address internal issuer1  = makeAddr("issuer1");
    address internal issuer2  = makeAddr("issuer2");
    address internal attacker = makeAddr("attacker");

    // ---------- Constants ----------
    uint256 internal constant INITIAL_GOV_SUPPLY = 100_000_000e18;
    uint256 internal constant POR_INITIAL        = 1_000_000e18;
    uint256 internal constant DEFAULT_STALE      = 3_600;

    // ---------- Deployed ----------
    GovernanceToken    internal gov;
    RWATimelock        internal timelock;
    RWAGovernor        internal governor;
    PriceOracle        internal oracle;
    IssuerLicenseNFT   internal license;
    MockAggregatorV3   internal porFeed;
    MockSequencerFeed  internal seqFeed;
    RWAToken           internal rwaImpl;
    RWAToken           internal rwa;
    AssetFactory       internal factory;
    RWAmmPool          internal pool;
    MockERC20          internal weth;
    RWAVault           internal vault;
    RewardDistributor  internal distributor;

    function _deployCore() internal {
        vm.startPrank(deployer);

        gov = new GovernanceToken(deployer, INITIAL_GOV_SUPPLY);

        address[] memory empty = new address[](0);
        address[] memory openExec = new address[](1);
        openExec[0] = address(0);
        timelock = new RWATimelock(2 days, empty, openExec, deployer);

        governor = new RWAGovernor(gov, timelock);

        timelock.grantRole(timelock.PROPOSER_ROLE(),  address(governor));
        timelock.grantRole(timelock.CANCELLER_ROLE(), address(governor));
        timelock.revokeRole(timelock.DEFAULT_ADMIN_ROLE(), deployer);

        seqFeed = new MockSequencerFeed();
        seqFeed.setUp(true);
        vm.warp(block.timestamp + 3601);

        porFeed = new MockAggregatorV3(18, "RWA PoR");
        porFeed.setAnswer(int256(POR_INITIAL));

        oracle = new PriceOracle(address(timelock), address(seqFeed));

        license = new IssuerLicenseNFT(address(timelock));

        rwaImpl = new RWAToken();

        factory = new AssetFactory(address(rwaImpl), address(timelock));

        bytes memory initData = abi.encodeCall(
            RWAToken.initialize,
            (
                "RWA Gold",
                "rwaGOLD",
                address(timelock),
                issuer1,
                address(timelock),
                address(timelock),
                address(porFeed),
                address(license),
                DEFAULT_STALE
            )
        );
        rwa = RWAToken(address(new ERC1967Proxy(address(rwaImpl), initData)));

        weth = new MockERC20("Wrapped Ether", "WETH", 18);
        pool = new RWAmmPool(address(rwa), address(weth));

        vault       = new RWAVault(rwa, address(timelock));
        distributor = new RewardDistributor(address(rwa), address(vault), address(timelock));

        vm.stopPrank();

        vm.startPrank(address(timelock));
        license.issueLicense(issuer1, "US-NY", uint64(block.timestamp + 365 days));
        vault.grantRole(vault.DISTRIBUTOR_ROLE(), address(distributor));
        vm.stopPrank();
    }

    function _mintRWAToAlice(uint256 amount) internal {
        vm.prank(issuer1);
        rwa.mint(alice, amount);
    }

    function _mintGovTo(address to, uint256 amount) internal {
        vm.prank(deployer);
        gov.transfer(to, amount);
    }

    function _grantVotingPower(address to, uint256 amount) internal {
        _mintGovTo(to, amount);
        vm.prank(to);
        gov.delegate(to);
    }
}
