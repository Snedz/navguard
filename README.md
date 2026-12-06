# NAV Guard

**Fail-closed pricing for Coinbase tokenized stocks on Base.** One onchain `check()` that lending desks, indexes and vaults call before they value a tokenized stock. The testnet demo relays official data with a hash receipt; the mainnet path (`ChainlinkNAVGuard`) has no publisher at all and reads the official Chainlink feeds directly. An onchain guard any lending, index or vault contract can call before it values a tokenized stock. It answers *"is it safe to price this, and at what official value?"* and says **no** when the official data says no.

Live demo: https://snedz.github.io/navguard/ · Video (60 s, captioned): https://snedz.github.io/navguard/navguard-demo.mp4 · Network: Base Sepolia (testnet) · Data: official [Coinbase Tokenized Stocks API](https://docs.base.org/sdks/tokenized-stocks/overview)

## Integrate in three lines

```solidity
import {INAVGuard} from "navguard/src/INAVGuard.sol";
(bool ok, uint8 reason, uint256 perTokenE8) = guard.check(stockToken);
if (!ok) revert DontPrice(stockToken, reason);   // fail closed
uint256 valueE8 = perTokenE8 * amountE8 / 1e8;   // multiplier already included
```

Full example: [`src/examples/MyVault.sol`](src/examples/MyVault.sol). Judges: [2-minute one-pager](https://snedz.github.io/navguard/judges.html).

## Why

From the official API at the snapshot in `snapshots/` (fetched Dec 5, 2026):

- **236** tokenized stocks on Base have live supply. Only **13** carry an official `nav_price`. Base's docs say: *"do not treat missing NAV data as a usable price."*
- **13** have `multiplier ≠ 1`. **SNDKc has multiplier 8.** `nav_price` is already a per-token, total-return value (underlying price × multiplier). An integrator who follows "always apply the multiplier" on top of `nav_price` values SNDKc collateral **8× too high** ($6,319.68 per token instead of $789.96).
- NAV feeds **freeze** off-hours and during corporate actions. The docs say: *"never settle or liquidate against a frozen feed."*

- Found while building: the API serializes `multiplier` as a JSON number with float precision (~17 significant digits), so 12 of 13 non-1 multipliers differ from the exact onchain WAD value in the last digits (GOOGLc: API `1000377118676784200`, onchain `1000377118676784179`). NAV Guard publishes the exact onchain value.

NAV Guard turns those rules into one onchain call.

## The docs this is built on (quoted)

- *"do not treat missing NAV data as a usable price."* ([Tokenized Stocks API overview](https://docs.base.org/sdks/tokenized-stocks/overview))
- *"Normal (paused = false): the feed publishes underlying price × multiplier."* and *"Coinbase feeds report Total Return Values"* ([List tokenized stocks: Price Feeds](https://docs.base.org/build-on-base/integrate-defi/list-tokenized-stocks)). So `nav_price` is already per token.
- *"One B20 token does not permanently equal one share. Always apply the current multiplier when converting between token units and the number of underlying shares."* (same page). Correct for shares, wrong on top of `nav_price`: that is the double count.
- *"never settle or liquidate against a frozen feed."* (same page)

## How it works

1. `publish.py` reads `GET https://api.coinbase.com/v1/tokenized-stocks`, saves the exact response to `snapshots/`, and posts each token's `nav_price`, `multiplier` and `nav_price_updated_at` to `NAVGuard` on Base Sepolia, keyed by the token's **real Base mainnet address**. Each batch logs `keccak256` of the raw API response, so anyone can re-hash the saved snapshot (`verify.py`) and match it to the `BatchPublished` event.
   **Cross-checked against Base mainnet before every publish (read-only):** each `nav_price` must equal the official Chainlink feed's `latestRoundData()` answer (feed list from `/nav-feeds`), and each `multiplier` must match the token contract's own `multiplier()`. Anything that doesn't match is published as no-price. The Chainlink round time is used as `navUpdatedAt`.
2. `NAVGuard.check(token)` returns `(ok, reason, valuePerTokenE8)`. It fails closed:
   - `UNKNOWN`: never published
   - `STALE_PUBLISH`: last publish older than 24h
   - `NO_NAV`: no official NAV, so no price is returned (never a guessed or last-known one)
   - `STALE_NAV`: `nav_price_updated_at` older than 96h (frozen feed)
   - `MULTIPLIER_CHANGED`: the multiplier moved since the last publish (corporate action in progress)
3. `GuardedQuote` is a no-custody example: it values a position through the guard and emits `Quoted(token, amount, officialUsd, doubleCountedUsd)` or `Refused(token, amount, reason)`. `GuardedLendingDemo` (below) puts the guard in a borrow path with testnet play tokens. **Nothing here touches a real tokenized stock or offers trading.**

## The guard in a capital path: `GuardedLendingDemo`

A toy lending desk (testnet, play tokens with no value) prices 100 play-SNDKc through NAV Guard at 50% LTV, keyed to the real SNDKc address. On every borrow it also computes the double-counted limit, so the event shows the size of the bug it avoided.

| | Limit | Result |
|---|---|---|
| Double-counted (nav_price × multiplier) | $315,984 | would have lent $100,000 |
| NAV Guard | $39,498 | **Refused** $100,000 ([tx](https://sepolia.basescan.org/tx/0xf22db5da837744ae77cba036971ed575268972820a1206abad1955d3a8fa6e92)), **Borrowed** $30,000 ([tx](https://sepolia.basescan.org/tx/0xb59325eac9d4503d61ae01807b85d7798893183ea43e4f48aef7b278e83f8890)) |

Desk: [0x3F757616d82f5051AAb0114d9F6B61135B3A5A82](https://sepolia.basescan.org/address/0x3F757616d82f5051AAb0114d9F6B61135B3A5A82). If the guard reports NO_NAV, STALE_NAV or MULTIPLIER_CHANGED, the limit is zero and every borrow is refused.

## The guard in an index: `GuardedIndex`

An equal-weight index (no custody) of 12 real tokenized stocks: ANTc, CRCLc, TSLAc, GOOGLc, SNDKc, MSTRc, RKTc, FUNc, LYFTc, APPc, QXOc, QBTSc. `rebalance()` keeps only names the guard says are safe to price and logs each dropped name with its reason. Live run: **6 kept, 6 dropped (NO_NAV), level $284.65** ([tx](https://sepolia.basescan.org/tx/0x6162b87142793304d51b0d300450071ba582fab010d99be35c9f086ce09ac2c0)).

## Mainnet path, no publisher: `ChainlinkNAVGuard`

`src/ChainlinkNAVGuard.sol` has the same `check()` but reads the official Coinbase Chainlink NAV feed and the token's own `multiplier()` directly on Base mainnet. A moved multiplier is refused until anyone calls `ackMultiplier()` after the feed has updated again (the docs say the feed freezes during a corporate action and resumes only when price and multiplier both reflect it).

It is tested against **real Base mainnet state** with a read-only fork, no transactions and no cost:

```bash
forge test --match-contract Fork --fork-url https://mainnet.base.org
# testRealSNDKcIsPricedPerToken: real SNDKc feed, multiplier 8e18, OK
# testRealRKTcRefused: no official feed -> NO_NAV
```

A read-only script runs it on real Base mainnet state with no key and no transaction ([`receipts/mainnet-check.txt`](receipts/mainnet-check.txt), block 66,689,352): SNDKc OK at $789.96 per token, TSLAc OK at $405.88, RKTc NO_NAV.

```bash
forge script script/MainnetCheck.s.sol --fork-url https://mainnet.base.org -vv
```

It is not deployed to mainnet (that needs real ETH). The testnet `NAVGuard` below is the live demo.

## Live receipts (Base Sepolia)

| What | Link |
|---|---|
| NAVGuard | [0x009960c48620a44b3eb769B9f138bFA9A3e6B70d](https://sepolia.basescan.org/address/0x009960c48620a44b3eb769B9f138bFA9A3e6B70d) |
| GuardedQuote | [0x9022fBBBeFC9EBa6fBbC064d06d823D546E0A793](https://sepolia.basescan.org/address/0x9022fBBBeFC9EBa6fBbC064d06d823D546E0A793) |
| Publish, latest (all 13 NAVs match Chainlink on Base mainnet) | [batch 1](https://sepolia.basescan.org/tx/0x8d7819402ec4df9bf1d1d4f6c70a33d80273c04931e49aba80b99e5a5d73d66a), [batch 2](https://sepolia.basescan.org/tx/0xbc4f4ed78aa91b5d131721f75f8d680297ec511a0f7b0d5de7137b75a2b87104) |
| MULTIPLIER_CHANGED fired: float→exact WAD switch on 12 tokens | [0x26e67c…eee3](https://sepolia.basescan.org/tx/0x26e67c64c2fa1d0c0ea5416364fa49f081d53752ca334c5294991c773f8aeee3) |
| First publish (API only, before the cross-check) | [batch 1](https://sepolia.basescan.org/tx/0xdf3061503976a56b23eff2bfd0e377da6ac35128c3aa4aea8355cdabfe900a33) |
| Quoted: 100 SNDKc = $78,996 official vs $631,968 double-counted | [0x803f0b…1703](https://sepolia.basescan.org/tx/0x803f0b3bf4ae2679d58103d58a597f8c0818cf6d9764cb31fcf53845296a1703) |
| Refused: RKTc, reason NO_NAV | [0xc487ca…b9d8](https://sepolia.basescan.org/tx/0xc487cad18264a06f74100e178d2a2ed2ea8dd2b35c29b5950a1b6dacff95b9d8) |

API response hash of the latest batch: `0x14d9a32b5fcba2a796dd1bfc5883d43ab1a1f95b14726f5cb99b8c3222067be7` (snapshot in `snapshots/`).

## Run it

```bash
forge test                       # 19 unit tests + 2 mainnet fork tests: fail-closed reasons, per-token value, double-count size, staleness, split refused until ack
python3 verify.py                # re-hash the saved official snapshot
GUARD=<address> PK=<testnet key from your env> python3 publish.py   # publish a fresh batch (never commit a key)
```

## Integration note

`doubleCountedValuePerTokenE8()` exists only so the demo can show the size of the bug. Never use it to price anything; use `check()`.

## Keeping it fresh

`STALE_PUBLISH` fires 24h after the last publish, by design. A keeper republishes the official data every 6 hours on Base Sepolia; if it ever stops, the guard refuses everything instead of serving old data.

## What it is not

- Not a trading tool and not a price feed for trading. It moves no tokens. Testnet only.
- Not decentralized yet: one publisher key posts the official API data. The hash receipt makes every batch checkable; every published NAV is already checked against the official Chainlink feed on mainnet; on a mainnet deploy the guard can read those feeds directly and drop the publisher.
- No users yet. Built solo in one evening for Base Stocks Maxxing.

MIT licence.
