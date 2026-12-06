// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {NAVGuard} from "./NAVGuard.sol";

/// @title GuardedQuote
/// @notice Example integration: values a collateral position through NAVGuard.
///         No custody, no transfers, no trading. It only quotes, and logs the result.
contract GuardedQuote {
    NAVGuard public immutable guard;

    event Quoted(address indexed token, uint256 tokenAmountE8, uint256 guardedUsdE8, uint256 doubleCountedUsdE8);
    event Refused(address indexed token, uint256 tokenAmountE8, NAVGuard.Reason reason);

    constructor(NAVGuard g) { guard = g; }

    /// @param tokenAmountE8 token amount with 8 decimals (Coinbase tokenized stocks use 8)
    function quote(address token, uint256 tokenAmountE8) external returns (bool ok, uint256 usdE8) {
        (bool safe, NAVGuard.Reason reason, uint256 perTokenE8) = guard.check(token);
        if (!safe) {
            emit Refused(token, tokenAmountE8, reason);
            return (false, 0);
        }
        usdE8 = perTokenE8 * tokenAmountE8 / 1e8;
        uint256 naive = guard.doubleCountedValuePerTokenE8(token) * tokenAmountE8 / 1e8;
        emit Quoted(token, tokenAmountE8, usdE8, naive);
        return (true, usdE8);
    }
}
