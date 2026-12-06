#!/usr/bin/env python3
"""Read the official Coinbase Tokenized Stocks API and publish per-token status to NAVGuard.
Usage: PK=<testnet key in env> python3 publish.py [--dry]
The key is read from the environment only. Never commit it."""
import json, os, subprocess, sys, time, urllib.request
from decimal import Decimal
API = "https://api.coinbase.com/v1/tokenized-stocks?page_size=500"
RPC = os.environ.get("RPC", "https://sepolia.base.org")
GUARD = os.environ["GUARD"]
BATCH = 120
MAINNET = os.environ.get("MAINNET_RPC", "https://mainnet.base.org")
FEEDS = "https://api.coinbase.com/v1/tokenized-stocks/nav-feeds"

def cast(*a):
    return subprocess.run(["cast", *a], check=True, capture_output=True, text=True).stdout.strip()

raw = urllib.request.urlopen(urllib.request.Request(API, headers={"User-Agent": "navguard"}), timeout=30).read()
fetched = int(time.time())
h = subprocess.run(["cast", "keccak"], input=raw, check=True, capture_output=True).stdout.decode().strip()
os.makedirs("snapshots", exist_ok=True)
path = f"snapshots/{fetched}.json"
open(path, "wb").write(raw)
toks = [t for t in json.loads(raw)["tokens"] if t.get("total_supply")]
feeds = {f["contract_address"].lower(): f["nav_feed_address"] for f in json.loads(urllib.request.urlopen(urllib.request.Request(FEEDS, headers={"User-Agent": "navguard"}), timeout=30).read())["nav_feeds"]}

def mainnet_check(t, navE8, mE18):
    """Cross-check the API against Base mainnet: the official Chainlink NAV feed and the token's own multiplier().
    Returns (ok, onchain_nav_updated_at, note). Read-only eth_calls, no transactions."""
    addr = t["contract_address"]
    try:
        m_onchain = int(cast("call", addr, "multiplier()(uint256)", "--rpc-url", MAINNET).split()[0])
    except Exception as e:
        return False, 0, f"multiplier() read failed: {e}"
    if abs(m_onchain - mE18) * 10**12 > m_onchain:  # API JSON multipliers are float64; allow rounding only
        return False, 0, f"multiplier mismatch api={mE18} onchain={m_onchain}"
    t["_m_onchain"] = m_onchain
    if not navE8:
        return True, 0, "no official NAV in API"
    feed = feeds.get(addr.lower())
    if not feed:
        return False, 0, "API has nav_price but no nav feed listed"
    out = cast("call", feed, "latestRoundData()(uint80,int256,uint256,uint256,uint80)", "--rpc-url", MAINNET).split("\n")
    answer, updated = int(out[1].split()[0]), int(out[3].split()[0])
    if answer != navE8:
        return False, updated, f"nav mismatch api={navE8} chainlink={answer}"
    return True, updated, f"chainlink {feed} matches"

rows = []
for t in toks:
    nav = t.get("nav_price")
    navE8 = int(Decimal(str(nav)) * 10**8) if nav else 0
    mE18 = int(Decimal(str(t.get("multiplier", 1))) * 10**18)
    from datetime import datetime
    nu = t.get("nav_price_updated_at")
    navAt = int(datetime.fromisoformat(nu.replace("Z", "+00:00")).timestamp()) if nu else 0
    ok, onchainAt, note = mainnet_check(t, navE8, mE18)
    if not ok and navE8:
        navE8 = 0  # fail closed: never publish a price the onchain sources do not confirm
    if onchainAt:
        navAt = onchainAt  # use the Chainlink round time as the source of truth
    mE18 = t.get("_m_onchain", mE18)  # publish the exact onchain WAD multiplier, not the float
    rows.append((t["contract_address"], navE8, mE18, t["symbol"], navAt, ok, note))
print("crosscheck failures:", [(r[3], r[6]) for r in rows if not r[5]])
print(f"snapshot {path} keccak {h} tokens_with_supply={len(rows)} priced={sum(1 for r in rows if r[1])}")
if "--dry" in sys.argv: sys.exit(0)
if "PK" not in os.environ:
    sys.exit("Set PK (a TESTNET key) in the environment. Never commit it.")
txs = []
for i in range(0, len(rows), BATCH):
    b = rows[i:i+BATCH]
    out = cast("send", GUARD, "publish(bytes32,uint64,address[],uint64[],uint128[],uint64[])", h, str(fetched),
               "[" + ",".join(r[0] for r in b) + "]", "[" + ",".join(str(r[1]) for r in b) + "]",
               "[" + ",".join(str(r[2]) for r in b) + "]", "[" + ",".join(str(r[4]) for r in b) + "]",
               "--rpc-url", RPC, "--private-key", os.environ["PK"], "--json")
    d = json.loads(out); txs.append(d["transactionHash"]); print("batch", i // BATCH, d["status"], d["transactionHash"], d["gasUsed"])
json.dump({"fetchedAt": fetched, "apiResponseHash": h, "snapshot": path, "txs": txs,
           "tokens": [{"address": r[0], "symbol": r[3], "navE8": r[1], "multiplierE18": str(r[2]), "navUpdatedAt": r[4], "mainnetCrossCheck": r[5], "note": r[6]} for r in rows]},
          open("snapshots/latest.json", "w"), indent=1)
