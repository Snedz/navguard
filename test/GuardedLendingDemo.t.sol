// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {NAVGuard} from "../src/NAVGuard.sol";
import {GuardedLendingDemo, TestToken} from "../src/GuardedLendingDemo.sol";

contract GuardedLendingDemoTest {
    NAVGuard g; GuardedLendingDemo desk; address constant REF = address(0x5d);
    function setUp() public {
        g = new NAVGuard();
        address[] memory t = new address[](1); uint64[] memory n = new uint64[](1); uint128[] memory m = new uint128[](1); uint64[] memory u = new uint64[](1);
        t[0] = REF; n[0] = 790e8; m[0] = 8e18; u[0] = uint64(block.timestamp);
        g.publish(bytes32(0), 1, t, n, m, u);
        desk = new GuardedLendingDemo(g, REF, "SNDKc");
        TestToken c = desk.collateral(); c.mint(address(this), 100e8); c.approve(address(desk), 100e8); desk.deposit(100e8);
    }
    function testLimits() public view {
        (uint256 lim, uint256 bug,) = desk.limits(address(this));
        require(lim == 100 * 790e8 / 2, "guarded 50% of $79,000");
        require(bug == lim * 8, "bug limit 8x");
    }
    function testOverBorrowRefused() public {
        require(!desk.borrow(100_000e8), "would pass with the bug, refused by guard");
        require(desk.debt(address(this)) == 0, "no debt");
    }
    function testBorrowWithinLimit() public {
        require(desk.borrow(30_000e8), "ok");
        require(desk.usd().balanceOf(address(this)) == 30_000e8, "minted");
    }
}
