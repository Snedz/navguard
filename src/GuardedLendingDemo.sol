// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {NAVGuard} from "./NAVGuard.sol";

/// @notice TESTNET-ONLY play token. No value. Anyone can mint. Not a tokenized stock.
contract TestToken {
    string public name; string public symbol; uint8 public constant decimals = 8;
    mapping(address => uint256) public balanceOf; mapping(address => mapping(address => uint256)) public allowance;
    address public immutable minter; bool public immutable openMint;
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    constructor(string memory n, string memory s, bool open) { name = n; symbol = s; minter = msg.sender; openMint = open; }
    function mint(address to, uint256 v) external { require(openMint || msg.sender == minter, "mint"); balanceOf[to] += v; emit Transfer(address(0), to, v); }
    function approve(address s, uint256 v) external returns (bool) { allowance[msg.sender][s] = v; emit Approval(msg.sender, s, v); return true; }
    function transfer(address to, uint256 v) external returns (bool) { balanceOf[msg.sender] -= v; balanceOf[to] += v; emit Transfer(msg.sender, to, v); return true; }
    function transferFrom(address f, address to, uint256 v) external returns (bool) {
        allowance[f][msg.sender] -= v; balanceOf[f] -= v; balanceOf[to] += v; emit Transfer(f, to, v); return true; }
}

/// @title GuardedLendingDemo (testnet only)
/// @notice A toy lending desk that prices play collateral through NAVGuard, using the guard's status
///         for a real Base mainnet tokenized-stock address. It compares itself with the common bug
///         (nav_price x multiplier) on every borrow. Play tokens only; no real assets, no trading.
contract GuardedLendingDemo {
    NAVGuard public immutable guard;
    TestToken public immutable collateral; // play stand-in, 8 decimals
    TestToken public immutable usd;        // play debt token, 8 decimals, minted by this desk
    address public immutable referenceToken; // real Base mainnet tokenized stock the collateral stands in for
    uint256 public constant LTV_BPS = 5000;  // 50%

    mapping(address => uint256) public deposited;
    mapping(address => uint256) public debt;

    event Borrowed(address indexed user, uint256 amountE8, uint256 limitE8, uint256 bugLimitE8);
    event Refused(address indexed user, uint256 amountE8, uint256 limitE8, uint256 bugLimitE8, NAVGuard.Reason reason);

    constructor(NAVGuard g, address ref, string memory sym) {
        guard = g; referenceToken = ref;
        collateral = new TestToken(string.concat("Play ", sym, " (testnet, no value)"), string.concat("play", sym), true);
        usd = new TestToken("Play USD (testnet, no value)", "playUSD", false);
    }

    function deposit(uint256 amountE8) external {
        collateral.transferFrom(msg.sender, address(this), amountE8);
        deposited[msg.sender] += amountE8;
    }

    function limits(address user) public view returns (uint256 limitE8, uint256 bugLimitE8, NAVGuard.Reason reason) {
        (bool ok, NAVGuard.Reason r, uint256 perToken) = guard.check(referenceToken);
        uint256 bugPerToken = guard.doubleCountedValuePerTokenE8(referenceToken);
        bugLimitE8 = deposited[user] * bugPerToken / 1e8 * LTV_BPS / 1e4;
        limitE8 = ok ? deposited[user] * perToken / 1e8 * LTV_BPS / 1e4 : 0;
        reason = r;
    }

    /// @notice Borrow play USD. Refused (event, no revert) when the guard says no or the amount
    ///         exceeds the guarded limit, even if the double-counted limit would have allowed it.
    function borrow(uint256 amountE8) external returns (bool) {
        (uint256 limitE8, uint256 bugLimitE8, NAVGuard.Reason r) = limits(msg.sender);
        if (debt[msg.sender] + amountE8 > limitE8) {
            emit Refused(msg.sender, amountE8, limitE8, bugLimitE8, r);
            return false;
        }
        debt[msg.sender] += amountE8;
        usd.mint(msg.sender, amountE8);
        emit Borrowed(msg.sender, amountE8, limitE8, bugLimitE8);
        return true;
    }
}
