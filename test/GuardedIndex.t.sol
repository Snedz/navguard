// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {NAVGuard} from "../src/NAVGuard.sol";
import {GuardedIndex} from "../src/GuardedIndex.sol";
contract GuardedIndexTest {
    function testDropsUnpriced() public {
        NAVGuard g = new NAVGuard();
        address[] memory t = new address[](3); uint64[] memory n = new uint64[](3); uint128[] memory m = new uint128[](3); uint64[] memory u = new uint64[](3);
        t[0] = address(1); n[0] = 100e8; m[0] = 1e18; u[0] = uint64(block.timestamp);
        t[1] = address(2); n[1] = 0;     m[1] = 1e18; u[1] = 0;
        t[2] = address(3); n[2] = 300e8; m[2] = 8e18; u[2] = uint64(block.timestamp);
        g.publish(bytes32(0), 1, t, n, m, u);
        address[] memory c = new address[](4); c[0] = address(1); c[1] = address(2); c[2] = address(3); c[3] = address(4);
        GuardedIndex ix = new GuardedIndex(g, c);
        (uint256 lvl, uint256 inc) = ix.rebalance();
        require(inc == 2 && lvl == 200e8, "two priced names, equal weight");
    }
}
