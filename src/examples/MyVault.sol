// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {INAVGuard} from "../INAVGuard.sol";

/// @notice The whole integration: three lines in your pricing function.
contract MyVault {
    INAVGuard public immutable guard;
    error DontPrice(address token, uint8 reason);

    constructor(INAVGuard g) { guard = g; }

    function collateralValueE8(address stockToken, uint256 amountE8) public view returns (uint256) {
        (bool ok, uint8 reason, uint256 perTokenE8) = guard.check(stockToken);
        if (!ok) revert DontPrice(stockToken, reason);      // fail closed
        return perTokenE8 * amountE8 / 1e8;                  // never multiply by multiplier() again
    }
}
