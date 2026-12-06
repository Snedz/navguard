// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title NAVGuard
/// @notice Onchain status of Coinbase tokenized stocks, copied from the official
///         Coinbase Tokenized Stocks API (https://api.coinbase.com/v1/tokenized-stocks).
///         Fail-closed: a token with no official NAV, no status, a stale status, or a
///         freshly changed multiplier is NOT safe to price. It never invents a price.
contract NAVGuard {
    enum Reason { OK, UNKNOWN, STALE_PUBLISH, NO_NAV, STALE_NAV, MULTIPLIER_CHANGED }

    struct Status {
        uint64 navE8;          // official nav_price per TOKEN, 8 decimals. Already total-return
                               // (underlying price x multiplier). 0 = no official NAV.
        uint128 multiplierE18; // shares per token, 18 decimals (WAD)
        uint64 updatedAt;      // block time of the publish
        uint64 navUpdatedAt;   // official nav_price_updated_at (unix seconds)
        uint64 multiplierChangedAt; // block time a multiplier change was seen; 0 = none pending.
                                    // Cleared only when the official NAV updates after the change.
    }

    address public immutable publisher;
    uint64 public constant MAX_AGE = 24 hours;      // publish freshness
    uint64 public constant MAX_NAV_AGE = 96 hours;  // covers a weekend + holiday; feeds freeze off-hours and in corporate actions
    mapping(address => Status) public statusOf; // key = token's Base mainnet address

    event BatchPublished(bytes32 indexed apiResponseHash, uint64 fetchedAt, uint256 tokens, uint256 priced);
    event StatusSet(address indexed token, uint64 navE8, uint128 multiplierE18, bool multiplierChangePending);

    error NotPublisher();
    error LengthMismatch();

    constructor() { publisher = msg.sender; }

    /// @param apiResponseHash keccak256 of the exact official API JSON this batch was read from
    function publish(
        bytes32 apiResponseHash,
        uint64 fetchedAt,
        address[] calldata tokens,
        uint64[] calldata navE8,
        uint128[] calldata multiplierE18,
        uint64[] calldata navUpdatedAt
    ) external {
        if (msg.sender != publisher) revert NotPublisher();
        if (tokens.length != navE8.length || tokens.length != multiplierE18.length || tokens.length != navUpdatedAt.length) revert LengthMismatch();
        uint256 priced;
        for (uint256 i; i < tokens.length; ++i) {
            Status storage s = statusOf[tokens[i]];
            if (s.updatedAt != 0 && s.multiplierE18 != multiplierE18[i]) s.multiplierChangedAt = uint64(block.timestamp);
            // A republish alone never clears a pending change: the official NAV must update after it.
            if (s.multiplierChangedAt != 0 && navUpdatedAt[i] > s.multiplierChangedAt) s.multiplierChangedAt = 0;
            s.navE8 = navE8[i];
            s.multiplierE18 = multiplierE18[i];
            s.updatedAt = uint64(block.timestamp);
            s.navUpdatedAt = navUpdatedAt[i];
            bool changed = s.multiplierChangedAt != 0;
            if (navE8[i] != 0) ++priced;
            emit StatusSet(tokens[i], navE8[i], multiplierE18[i], changed);
        }
        emit BatchPublished(apiResponseHash, fetchedAt, tokens.length, priced);
    }

    /// @notice Is it safe to price this token, and what is one token worth in USD (8 decimals)?
    function check(address token) public view returns (bool ok, Reason reason, uint256 valuePerTokenE8) {
        Status memory s = statusOf[token];
        if (s.updatedAt == 0) return (false, Reason.UNKNOWN, 0);
        if (block.timestamp > s.updatedAt + MAX_AGE) return (false, Reason.STALE_PUBLISH, 0);
        if (s.navE8 == 0) return (false, Reason.NO_NAV, 0);
        if (block.timestamp > s.navUpdatedAt + MAX_NAV_AGE) return (false, Reason.STALE_NAV, 0);
        if (s.multiplierChangedAt != 0) return (false, Reason.MULTIPLIER_CHANGED, 0);
        // nav_price is already per token (total-return). Do NOT multiply by the multiplier again.
        return (true, Reason.OK, s.navE8);
    }

    /// @notice The common integration bug: applying the multiplier on top of nav_price,
    ///         which already includes it. Exposed only so the demo can show the error size.
    function doubleCountedValuePerTokenE8(address token) external view returns (uint256) {
        Status memory s = statusOf[token];
        return uint256(s.navE8) * s.multiplierE18 / 1e18;
    }
}
