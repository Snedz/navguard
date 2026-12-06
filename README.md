# NAV Guard

**Fail-closed pricing for Coinbase tokenized stocks on Base.** An onchain guard any lending, index or vault contract can call before it values a tokenized stock. It answers *"is it safe to price this, and at what official value?"* and says **no** when the official data says no.

Live demo: https://snedz.github.io/navguard/ · Network: Base Sepolia (testnet) · Data: official [Coinbase Tokenized Stocks API](https://docs.base.org/sdks/tokenized-stocks/overview)

## Why

From the official API at the snapshot in `snapshots/` (fetched Dec 5, 2026):

- **236** tokenized stocks on Base have live supply. Only **13** carry an official `nav_price`. Base's docs say: *"do not treat missing NAV data as a usable price."*
- **13** have `multiplier ≠ 1`. **SNDKc has multiplier 8.** `nav_price` is already a per-token, total-return value (underlying price × multiplier). An integrator who follows "always apply the multiplier" on top of `nav_price` values SNDKc collateral **8× too high** ($6,319.68 per token instead of $789.96).
- NAV feeds **freeze** off-hours and during corporate actions. The docs say: *"never settle or liquidate against a frozen feed."*

NAV Guard turns those three rules into one onchain call.

## How it works

1. `publish.py` reads `GET https://api.coinbase.com/v1/tokenized-stocks`, saves the exact response to `snapshots/`, and posts each token's `nav_price`, `multiplier` and `nav_price_updated_at` to `NAVGuard` on Base Sepolia, keyed by the token's **real Base mainnet address**. Each batch logs `keccak256` of the raw API response, so anyone can re-hash the saved snapshot (`verify.py`) and match it to the `BatchPublished` event.
2. `NAVGuard.check(token)` returns `(ok, reason, valuePerTokenE8)`. It fails closed:
   - `UNKNOWN`: never published
   - `STALE_PUBLISH`: last publish older than 24h
   - `NO_NAV`: no official NAV, so no price is returned (never a guessed or last-known one)
   - `STALE_NAV`: `nav_price_updated_at` older than 96h (frozen feed)
   - `MULTIPLIER_CHANGED`: the multiplier moved since the last publish (corporate action in progress)
3. `GuardedQuote` is an example integration. It values a position through the guard and emits `Quoted(token, amount, officialUsd, doubleCountedUsd)` or `Refused(token, amount, reason)`. **It holds no tokens and has no transfer, swap or order functions.**

## Live receipts (Base Sepolia)

| What | Link |
|---|---|
| NAVGuard | [0x009960c48620a44b3eb769B9f138bFA9A3e6B70d](https://sepolia.basescan.org/address/0x009960c48620a44b3eb769B9f138bFA9A3e6B70d) |
| GuardedQuote | [0x9022fBBBeFC9EBa6fBbC064d06d823D546E0A793](https://sepolia.basescan.org/address/0x9022fBBBeFC9EBa6fBbC064d06d823D546E0A793) |
| Publish batch 1 (120 tokens) | [0xdf3061…0a33](https://sepolia.basescan.org/tx/0xdf3061503976a56b23eff2bfd0e377da6ac35128c3aa4aea8355cdabfe900a33) |
| Publish batch 2 (116 tokens) | [0x155846…e3f9](https://sepolia.basescan.org/tx/0x155846a26e4d9440347547e0e56c76ae88b2c6f4eb5463967535c70279b3e3f9) |
| Quoted: 100 SNDKc = $78,996 official vs $631,968 double-counted | [0x803f0b…1703](https://sepolia.basescan.org/tx/0x803f0b3bf4ae2679d58103d58a597f8c0818cf6d9764cb31fcf53845296a1703) |
| Refused: RKTc, reason NO_NAV | [0xc487ca…b9d8](https://sepolia.basescan.org/tx/0xc487cad18264a06f74100e178d2a2ed2ea8dd2b35c29b5950a1b6dacff95b9d8) |

API response hash for these batches: `0xfc08ca327805af3a390dc19a8ec8d8cb30f6f4a8b29f41e3c01183cf70b69269`.

## Run it

```bash
forge test                       # 10 tests: fail-closed reasons, per-token value, double-count size, staleness
python3 verify.py                # re-hash the saved official snapshot
GUARD=<address> PK=<testnet key from your env> python3 publish.py   # publish a fresh batch (never commit a key)
```

## What it is not

- Not a trading tool and not a price feed for trading. It moves no tokens. Testnet only.
- Not decentralized yet: one publisher key posts the official API data. The hash receipt makes every batch checkable; the next step is reading the official Chainlink feeds (`/nav-feeds`) directly onchain on Base mainnet instead of relaying the API.
- No users yet. Built solo in one evening for Base Stocks Maxxing.

MIT licence.
