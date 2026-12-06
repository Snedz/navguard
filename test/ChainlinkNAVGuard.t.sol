// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ChainlinkNAVGuard} from "../src/ChainlinkNAVGuard.sol";

contract MockFeed { int256 public a; uint256 public t;
    function set(int256 _a, uint256 _t) external { a = _a; t = _t; }
    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80) { return (1, a, t, t, 1); }
    function decimals() external pure returns (uint8) { return 8; } }
contract MockB20 { uint256 public multiplier = 8e18; function setM(uint256 m) external { multiplier = m; } }
interface Vm { function warp(uint256) external; }

contract ChainlinkNAVGuardTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    ChainlinkNAVGuard g; MockFeed f; MockB20 tk;

    function setUp() public {
        vm.warp(1_800_000_000);
        g = new ChainlinkNAVGuard(); f = new MockFeed(); tk = new MockB20();
        f.set(790e8, block.timestamp); g.setFeed(address(tk), address(f));
    }
    function testOk() public view { (bool ok,, uint256 v) = g.check(address(tk)); require(ok && v == 790e8, "ok"); }
    function testSplitRefusedUntilAck() public {
        tk.setM(80e18); // 10:1 split
        (bool ok, ChainlinkNAVGuard.Reason r,) = g.check(address(tk));
        require(!ok && r == ChainlinkNAVGuard.Reason.MULTIPLIER_CHANGED, "refused");
        f.set(790e8, block.timestamp); g.ackMultiplier(address(tk));
        (ok,,) = g.check(address(tk)); require(ok, "acked");
    }
    function testFrozenFeedRefused() public {
        vm.warp(block.timestamp + 97 hours);
        (bool ok, ChainlinkNAVGuard.Reason r,) = g.check(address(tk));
        require(!ok && r == ChainlinkNAVGuard.Reason.STALE_NAV, "stale");
    }
    function testNoFeedRefused() public view {
        (bool ok, ChainlinkNAVGuard.Reason r,) = g.check(address(0xBEEF));
        require(!ok && r == ChainlinkNAVGuard.Reason.NO_NAV, "nofeed");
    }
}
