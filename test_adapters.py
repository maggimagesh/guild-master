#!/usr/bin/env python3
"""Fidelity check: the normalized stream of each REAL recorded session must end the way the real run ended."""
import json, os
from adapters import replay, test_result, command_kind, unwrap, ClaudeAdapter, CodexAdapter

# Ground truth checked by hand against the raw recordings; shared with the Godot fidelity test (main.gd --fidelity).
EXPECTED = {f"sessions/{m['file']}.raw.jsonl": m["expected"] for m in json.load(open("sessions/sessions.json"))}

missing = [p for p in EXPECTED if not os.path.exists(p)]
if missing:
    print("SKIP recorded-session checks (not recorded yet: tools/record_session.py):", ", ".join(missing))
for path, want in EXPECTED.items():
    if path in missing: continue
    ev = replay(path)
    ends = [e for e in ev if e["type"] == "end"]
    assert len(ends) == 1 and ends[0]["status"] == want, (path, ends)
    assert all(set(e) >= {"t", "agent", "type", "tool", "target", "status", "summary", "raw_ref"} for e in ev)
    assert [e["t"] for e in ev] == sorted(e["t"] for e in ev), path
    assert not any(e["type"] == "warning" and e["status"] == "fail" for e in ev), "startup config noise counted as failure"

# Test summaries from real runners
assert test_result("Ran 2 tests in 0.001s\n\nOK") == ("pass", 2, 0)
assert test_result("Ran 3 tests in 0.1s\n\nFAILED (failures=1, errors=1)") == ("fail", 1, 2)
assert test_result("===== 4 passed, 1 failed in 0.12s =====") == ("fail", 4, 1)
assert test_result("===== 5 passed in 0.12s =====") == ("pass", 5, 0)
assert test_result("all good") is None

assert command_kind("cat a.py | grep 'x|y'") == "scout"
assert command_kind("rm -rf build") == "channel"
assert command_kind("python3 -m pytest") == "channel"
assert unwrap("/bin/bash -lc 'python3 -m unittest -v'") == "python3 -m unittest -v"

# A stream that stops without a result (crash/timeout/kill) is a failure, never a silent success.
import tempfile, os
with tempfile.NamedTemporaryFile("w", suffix=".jsonl", delete=False) as f:
    f.write(json.dumps({"t": 0.1, "line": json.dumps({"type": "thread.started", "thread_id": "x"})}) + "\n")
assert replay(f.name)[-1]["status"] == "failure"; os.unlink(f.name)

# Plan items drive monster HP; no plan → no plan event (the client shows an indeterminate bar).
c = ClaudeAdapter()
e = c.feed(1, 1, {"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "a", "name": "TodoWrite",
      "input": {"todos": [{"status": "completed"}, {"status": "pending"}, {"status": "in_progress"}]}}]}})
assert e[0]["type"] == "plan" and (e[0]["done"], e[0]["total"]) == (1, 3)
x = CodexAdapter()
x.feed(0, 1, {"type": "turn.started"})
assert x.feed(1, 2, {"type": "item.completed", "item": {"type": "error", "message": "boom"}})[0]["status"] == "fail"
assert x.feed(2, 3, {"type": "turn.completed"})[0]["status"] == "failure"
print("ok")
