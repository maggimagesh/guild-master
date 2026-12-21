#!/usr/bin/env python3
"""Prefix every stdin line with its arrival time: {"t": seconds_since_start, "line": "<raw>"} — for recording sessions."""
import json, sys, time
t0 = time.time()
for raw in sys.stdin:
    sys.stdout.write(json.dumps({"t": round(time.time() - t0, 3), "line": raw.rstrip("\n")}) + "\n"); sys.stdout.flush()
