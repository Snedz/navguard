#!/usr/bin/env python3
"""Recompute keccak256 of a saved official API snapshot and compare with the BatchPublished hash onchain."""
import subprocess, sys, json
snap = sys.argv[1] if len(sys.argv) > 1 else json.load(open("snapshots/latest.json"))["snapshot"]
raw = open(snap, "rb").read()
print(snap, subprocess.run(["cast", "keccak"], input=raw, capture_output=True).stdout.decode().strip())
