// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IIssuerLicense {
    /// @notice Returns true iff `issuer` holds an unrevoked, unexpired license.
    function isActiveIssuer(address issuer) external view returns (bool);
}
