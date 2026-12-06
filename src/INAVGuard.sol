// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Import this in your lending desk, index or vault.
/// Base Sepolia: 0x009960c48620a44b3eb769B9f138bFA9A3e6B70d (NAVGuard).
/// Mainnet path: ChainlinkNAVGuard exposes the same check().
interface INAVGuard {
    /// reason: 0 OK, 1 UNKNOWN, 2 STALE_PUBLISH, 3 NO_NAV, 4 STALE_NAV, 5 MULTIPLIER_CHANGED
    /// valuePerTokenE8: official USD value of ONE token, 8 decimals, multiplier already included.
    function check(address token) external view returns (bool ok, uint8 reason, uint256 valuePerTokenE8);
}
