// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {ChainlinkNAVGuard} from "../src/ChainlinkNAVGuard.sol";


/// Read-only simulation on real Base mainnet state. No broadcast, no key, $0:
///   forge script script/MainnetCheck.s.sol --fork-url https://mainnet.base.org -vv
contract MainnetCheck {
    event log_named_uint(string, uint256);
    function run() external {
        address[3] memory tokens = [0xb200000000000000000000397293Cb8cda9a10c5, 0xb200000000000000000000000D3176ee4af1102d, 0xb2000000000000000000001e800a7f5189430cD0];
        address[3] memory feeds = [0x388b0dC46C0Fb05A74BeE0994fa5b02c6Fcca2eA, address(0), 0xFaf869185383a24F8cb00e27BdA6b63B9905DCb4];
        string[3] memory names = ["SNDKc", "RKTc", "TSLAc"];
        ChainlinkNAVGuard g = new ChainlinkNAVGuard();
        for (uint256 i; i < 3; ++i) if (feeds[i] != address(0)) g.setFeed(tokens[i], feeds[i]);
        emit log_named_uint("block", block.number);
        for (uint256 i; i < 3; ++i) {
            (bool ok, ChainlinkNAVGuard.Reason r, uint256 v) = g.check(tokens[i]);
            emit log_named_uint(string.concat(names[i], " ok"), ok ? 1 : 0);
            emit log_named_uint(string.concat(names[i], " reason"), uint8(r));
            emit log_named_uint(string.concat(names[i], " valuePerTokenE8"), v);
        }
    }
}
