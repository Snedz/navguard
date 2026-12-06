// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IAggregatorV3 {
    function latestRoundData() external view returns (uint80, int256, uint256, uint256 updatedAt, uint80);
    function decimals() external view returns (uint8);
}

interface IB20Multiplier {
    function multiplier() external view returns (uint256);
}

/// @title ChainlinkNAVGuard (mainnet path, no publisher)
/// @notice Same fail-closed check() as NAVGuard, but reads the official Coinbase Chainlink NAV feed
///         and the token's own multiplier() directly. A keeper only "acknowledges" multipliers, so a
///         multiplier that moves (corporate action) is refused until acknowledged after the feed resumes.
contract ChainlinkNAVGuard {
    enum Reason { OK, UNKNOWN, STALE_PUBLISH, NO_NAV, STALE_NAV, MULTIPLIER_CHANGED }

    uint256 public constant MAX_NAV_AGE = 96 hours;
    address public immutable owner;
    mapping(address => address) public feedOf;          // token => official NAV feed (from /nav-feeds)
    mapping(address => uint256) public ackedMultiplier; // last multiplier seen with a live feed

    event FeedSet(address indexed token, address indexed feed, uint256 multiplier);
    event MultiplierAcked(address indexed token, uint256 multiplier);

    constructor() { owner = msg.sender; }

    function setFeed(address token, address feed) external {
        require(msg.sender == owner, "owner");
        feedOf[token] = feed;
        uint256 m = IB20Multiplier(token).multiplier();
        ackedMultiplier[token] = m;
        emit FeedSet(token, feed, m);
    }

    /// @notice Anyone can acknowledge a new multiplier once the feed has updated after it.
    function ackMultiplier(address token) external {
        address f = feedOf[token];
        require(f != address(0), "no feed");
        (, , , uint256 updatedAt,) = IAggregatorV3(f).latestRoundData();
        require(block.timestamp <= updatedAt + MAX_NAV_AGE, "feed stale");
        uint256 m = IB20Multiplier(token).multiplier();
        ackedMultiplier[token] = m;
        emit MultiplierAcked(token, m);
    }

    function check(address token) public view returns (bool ok, Reason reason, uint256 valuePerTokenE8) {
        address f = feedOf[token];
        if (f == address(0)) return (false, Reason.NO_NAV, 0);
        (, int256 answer, , uint256 updatedAt,) = IAggregatorV3(f).latestRoundData();
        if (answer <= 0) return (false, Reason.NO_NAV, 0);
        if (block.timestamp > updatedAt + MAX_NAV_AGE) return (false, Reason.STALE_NAV, 0);
        uint256 m = IB20Multiplier(token).multiplier();
        if (m == 0) return (false, Reason.NO_NAV, 0);
        if (m != ackedMultiplier[token]) return (false, Reason.MULTIPLIER_CHANGED, 0);
        return (true, Reason.OK, uint256(answer)); // per token, total-return, 8 decimals
    }
}
