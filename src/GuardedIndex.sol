// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {NAVGuard} from "./NAVGuard.sol";

/// @title GuardedIndex (example, no custody)
/// @notice An equal-weight index of Coinbase tokenized stocks that only includes constituents
///         NAV Guard says are safe to price. Refused names are dropped and logged with their reason.
///         It holds nothing and trades nothing: it computes and records the index level.
contract GuardedIndex {
    NAVGuard public immutable guard;
    address[] public candidates;
    uint256 public lastLevelE8;     // average official value per token of included names
    uint256 public lastIncluded;

    event Constituent(address indexed token, bool included, NAVGuard.Reason reason, uint256 valueE8);
    event Rebalanced(uint256 included, uint256 excluded, uint256 levelE8);

    constructor(NAVGuard g, address[] memory c) { guard = g; candidates = c; }

    function rebalance() external returns (uint256 levelE8, uint256 included) {
        uint256 sum;
        for (uint256 i; i < candidates.length; ++i) {
            (bool ok, NAVGuard.Reason r, uint256 v) = guard.check(candidates[i]);
            emit Constituent(candidates[i], ok, r, v);
            if (ok) { sum += v; ++included; }
        }
        levelE8 = included == 0 ? 0 : sum / included;
        lastLevelE8 = levelE8; lastIncluded = included;
        emit Rebalanced(included, candidates.length - included, levelE8);
    }
}
