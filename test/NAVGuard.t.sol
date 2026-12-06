// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {NAVGuard} from "../src/NAVGuard.sol";
import {GuardedQuote} from "../src/GuardedQuote.sol";

interface Vm { function warp(uint256) external; }

contract NAVGuardTest {
    NAVGuard g;
    GuardedQuote q;
    address constant PRICED = address(0x1);
    address constant NONAV = address(0x2);
    address constant SPLIT = address(0x3);

    function setUp() public {
        g = new NAVGuard();
        q = new GuardedQuote(g);
        _pub(1e18, 8e18);
    }

    function _pub(uint128 m1, uint128 m3) internal {
        address[] memory t = new address[](3);
        uint64[] memory n = new uint64[](3);
        uint128[] memory m = new uint128[](3);
        uint64[] memory u = new uint64[](3);
        u[0] = uint64(block.timestamp); u[1] = 0; u[2] = uint64(block.timestamp);
        t[0] = PRICED; n[0] = 100e8; m[0] = m1;
        t[1] = NONAV;  n[1] = 0;     m[1] = 1e18;
        t[2] = SPLIT;  n[2] = 790e8; m[2] = m3;
        g.publish(bytes32(uint256(1)), 1, t, n, m, u);
    }

    function testPricedIsOk() public view {
        (bool ok, NAVGuard.Reason r, uint256 v) = g.check(PRICED);
        require(ok && r == NAVGuard.Reason.OK && v == 100e8, "priced");
    }

    function testNoNavRefused() public view {
        (bool ok, NAVGuard.Reason r,) = g.check(NONAV);
        require(!ok && r == NAVGuard.Reason.NO_NAV, "nonav");
    }

    function testUnknownRefused() public view {
        (bool ok, NAVGuard.Reason r,) = g.check(address(0xdead));
        require(!ok && r == NAVGuard.Reason.UNKNOWN, "unknown");
    }

    function testMultiplierAwareValue() public view {
        (, , uint256 v) = g.check(SPLIT);
        require(v == 790e8, "nav is per token already");
        require(g.doubleCountedValuePerTokenE8(SPLIT) == 790e8 * 8, "double count is 8x");
    }

    function testMultiplierChangeRefused() public {
        _pub(1e18, 9e18);
        (bool ok, NAVGuard.Reason r,) = g.check(SPLIT);
        require(!ok && r == NAVGuard.Reason.MULTIPLIER_CHANGED, "changed");
        (bool ok2,,) = g.check(PRICED);
        require(ok2, "unchanged stays ok");
    }

    function testRepublishDoesNotLaunderMultiplierChange() public {
        Vm vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
        vm.warp(block.timestamp + 3 hours);
        uint64 oldNav = uint64(block.timestamp - 2 hours);
        _pubAt(9e18, oldNav);                 // multiplier change seen, NAV not updated since
        _pubAt(9e18, oldNav);                 // routine republish, same stale NAV time
        (bool ok, NAVGuard.Reason r,) = g.check(SPLIT);
        require(!ok && r == NAVGuard.Reason.MULTIPLIER_CHANGED, "still refused");
        vm.warp(block.timestamp + 1 hours);
        _pubAt(9e18, uint64(block.timestamp)); // official NAV updated after the change
        (ok,,) = g.check(SPLIT);
        require(ok, "cleared by a fresh official NAV");
    }

    function _pubAt(uint128 m3, uint64 navAt) internal {
        address[] memory t = new address[](1); uint64[] memory n = new uint64[](1); uint128[] memory m = new uint128[](1); uint64[] memory u = new uint64[](1);
        t[0] = SPLIT; n[0] = 790e8; m[0] = m3; u[0] = navAt;
        g.publish(bytes32(0), 1, t, n, m, u);
    }

    function testQuoteRefusesNoNav() public {
        (bool ok, uint256 usd) = q.quote(NONAV, 1e8);
        require(!ok && usd == 0, "quote nonav");
    }

    function testQuoteValues() public {
        (bool ok, uint256 usd) = q.quote(SPLIT, 2e8);
        require(ok && usd == 2 * 790e8, "quote");
    }

    function testStaleNavRefused() public {
        Vm(address(uint160(uint256(keccak256("hevm cheat code"))))).warp(block.timestamp + 97 hours);
        _pub(1e18, 8e18);
        // republished just now, but the old navUpdatedAt values were re-sent as block.timestamp, so use a manual stale publish
        address[] memory tk = new address[](1); uint64[] memory n = new uint64[](1); uint128[] memory m = new uint128[](1); uint64[] memory u = new uint64[](1);
        tk[0] = PRICED; n[0] = 100e8; m[0] = 1e18; u[0] = uint64(block.timestamp - 97 hours);
        g.publish(bytes32(0), 1, tk, n, m, u);
        (bool ok, NAVGuard.Reason r,) = g.check(PRICED);
        require(!ok && r == NAVGuard.Reason.STALE_NAV, "stale nav");
    }

    function testStalePublishRefused() public {
        Vm(address(uint160(uint256(keccak256("hevm cheat code"))))).warp(block.timestamp + 25 hours);
        (bool ok, NAVGuard.Reason r,) = g.check(PRICED);
        require(!ok && r == NAVGuard.Reason.STALE_PUBLISH, "stale publish");
    }

    function testOnlyPublisher() public {
        NAVGuard other = new NAVGuard();
        (bool success,) = address(other).call(abi.encodeWithSignature("publisher()"));
        require(success, "call");
        require(other.publisher() == address(this), "pub");
    }
}
