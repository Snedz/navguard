// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {NAVGuard} from "../src/NAVGuard.sol";
import {INAVGuard} from "../src/INAVGuard.sol";
import {MyVault} from "../src/examples/MyVault.sol";
contract InterfaceTest {
    function testMyVaultUsesInterface() public {
        NAVGuard g = new NAVGuard();
        address[] memory t = new address[](2); uint64[] memory n = new uint64[](2); uint128[] memory m = new uint128[](2); uint64[] memory u = new uint64[](2);
        t[0] = address(7); n[0] = 790e8; m[0] = 8e18; u[0] = uint64(block.timestamp);
        t[1] = address(8); n[1] = 0; m[1] = 1e18; u[1] = 0;
        g.publish(bytes32(0), 1, t, n, m, u);
        MyVault v = new MyVault(INAVGuard(address(g)));
        require(v.collateralValueE8(address(7), 100e8) == 79_000e8, "value");
        try v.collateralValueE8(address(8), 1e8) returns (uint256) { revert("should refuse"); } catch {}
    }
}
