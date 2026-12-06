// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ChainlinkNAVGuard} from "../src/ChainlinkNAVGuard.sol";

/// Run against real Base mainnet state (read-only fork, no transactions):
///   forge test --match-contract Fork --fork-url https://mainnet.base.org
contract ForkChainlinkNAVGuardTest {
    address constant SNDKc = 0xb200000000000000000000397293Cb8cda9a10c5;
    address constant SNDKc_FEED = 0x388b0dC46C0Fb05A74BeE0994fa5b02c6Fcca2eA;
    address constant RKTc = 0xb200000000000000000000000D3176ee4af1102d; // no official NAV feed
    ChainlinkNAVGuard g;

    function setUp() public {
        if (block.chainid != 8453) return;
        g = new ChainlinkNAVGuard();
        g.setFeed(SNDKc, SNDKc_FEED);
    }

    function testRealSNDKcIsPricedPerToken() public view {
        if (block.chainid != 8453) return;
        (bool ok, ChainlinkNAVGuard.Reason r, uint256 v) = g.check(SNDKc);
        require(ok && r == ChainlinkNAVGuard.Reason.OK, "SNDKc ok");
        require(v > 0, "value");
        require(g.ackedMultiplier(SNDKc) == 8e18, "SNDKc multiplier is 8");
    }

    function testRealRKTcRefused() public view {
        if (block.chainid != 8453) return;
        (bool ok, ChainlinkNAVGuard.Reason r,) = g.check(RKTc);
        require(!ok && r == ChainlinkNAVGuard.Reason.NO_NAV, "RKTc refused");
    }
}
