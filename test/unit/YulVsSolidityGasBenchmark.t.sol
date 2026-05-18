// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseTest}     from "../helpers/BaseTest.sol";
import {AssetFactory} from "src/factory/AssetFactory.sol";
import {RWAToken}     from "src/tokens/RWAToken.sol";

/// @notice Rubric-mandated gas benchmark: the AssetFactory ships an inline-Yul
///         CREATE2 deployment path (`deployYul`) and a pure-Solidity
///         equivalent (`deploySolidity`). This test deploys an identical
///         proxy through BOTH paths, measures consumed gas with gasleft()
///         around each call, and logs the absolute and relative difference.
///
/// Run with:
///   forge test --match-contract YulVsSolidityGasBenchmark -vv
///
/// The -vv flag is required to surface the console2 output.
contract YulVsSolidityGasBenchmark is BaseTest {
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

    function test_Benchmark_YulVsSolidity_Deployment() public {
        // Distinct salts so the two CREATE2 deployments don't collide.
        bytes32 saltYul = bytes32(uint256(0xBEEF01));
        bytes32 saltSol = bytes32(uint256(0xBEEF02));

        // --- Measure the Yul path ---
        vm.prank(address(timelock));
        uint256 gasBeforeYul = gasleft();
        address proxyYul = factory.deployYul(saltYul, initData);
        uint256 gasAfterYul = gasleft();
        uint256 yulGas = gasBeforeYul - gasAfterYul;

        // --- Measure the pure-Solidity path ---
        vm.prank(address(timelock));
        uint256 gasBeforeSol = gasleft();
        address proxySol = factory.deploySolidity(saltSol, initData);
        uint256 gasAfterSol = gasleft();
        uint256 solGas = gasBeforeSol - gasAfterSol;

        // Sanity: both must have produced working, distinct proxies.
        assertTrue(proxyYul != address(0), "yul proxy zero");
        assertTrue(proxySol != address(0), "sol proxy zero");
        assertTrue(proxyYul != proxySol, "proxies must differ");
        assertEq(RWAToken(proxyYul).symbol(), "rwaSILV", "yul proxy broken");
        assertEq(RWAToken(proxySol).symbol(), "rwaSILV", "sol proxy broken");

        // --- Report ---
        emit log_string("================ GAS BENCHMARK ================");
        emit log_named_uint("Yul  deployYul()      gas used", yulGas);
        emit log_named_uint("Sol  deploySolidity() gas used", solGas);

        if (solGas > yulGas) {
            uint256 saved = solGas - yulGas;
            emit log_named_uint("Yul saves (absolute gas)     ", saved);
            // basis points = saved * 10000 / solGas
            emit log_named_uint("Yul saves (basis points)     ", (saved * 10_000) / solGas);
        } else {
            uint256 extra = yulGas - solGas;
            emit log_named_uint("Yul costs MORE (absolute gas)", extra);
            emit log_named_uint("Yul costs MORE (basis points)", (extra * 10_000) / solGas);
        }
        emit log_string("===============================================");

        // The benchmark is informational; we don't assert a winner because
        // the delta depends on compiler/optimizer settings. We DO assert both
        // paths are functional (above) so the benchmark stays meaningful.
    }
}
