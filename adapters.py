#!/usr/bin/env python3
"""Normalize Claude Code stream-json and Codex `exec --json` output into one event schema.

Every event: {t, agent, type, tool, target, status, summary, raw_ref} (+ done/total for plans, cost/tokens on end).
types: scout (read/search), attack (edit/write), channel (a command), test, plan, chat, thinking, warning, end.
`raw_ref` is the line number in the raw recording, so every beat can be traced to the real CLI line behind it.

CLI:  python3 adapters.py sessions/x.raw.jsonl [--agent codex]   -> normalized events, one JSON per line
"""
import json, re, shlex, sys

SCOUT_TOOLS = {"Read", "Grep", "Glob", "LS", "WebFetch", "WebSearch", "NotebookRead"}
ATTACK_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
READ_ONLY = re.compile(r"^(cat|ls|grep|rg|find|head|tail|wc|pwd|echo|which|tree|file|stat|less|more|du|df|nl|sort|uniq"
                       r"|sed\s+-n|awk|git\s+(status|diff|log|show|branch|blame))\b")


def ev(t, agent, type_, tool="", target="", status="", summary="", raw_ref=0, **extra):
    return {"t": t, "agent": agent, "type": type_, "tool": tool, "target": str(target)[:200], "status": status,
            "summary": str(summary)[:600], "raw_ref": raw_ref, **extra}


def test_result(text):
    """(pass|fail, passed, failed) from a unittest/pytest summary, or None if the output has no test summary."""
    m = re.search(r"Ran (\d+) tests? in [\d.]+s\s*\n+\s*(OK|FAILED)(?: \(([^)]*)\))?", text or "")
    if m:
        ran, bad = int(m.group(1)), sum(int(n) for n in re.findall(r"(?:failures|errors)=(\d+)", m.group(3) or ""))
        return ("pass" if m.group(2) == "OK" else "fail"), ran - bad, bad
    passed = re.search(r"(\d+) passed", text or "")
    failed = re.search(r"(\d+) (?:failed|errors?)\b", text or "")
    if (passed or failed) and re.search(r"=+ .*(passed|failed|error).* in [\d.]+s", text or ""):
        p, f = int(passed.group(1)) if passed else 0, int(failed.group(1)) if failed else 0
        return ("fail" if f else "pass"), p, f
    return None


def unwrap(cmd):
    """`/bin/bash -lc 'x'` (how Codex reports commands) -> `x`."""
    m = re.match(r"^\S*(?:ba|z)?sh\s+-l?c\s+(.*)$", cmd or "", re.S)
    if m:
        try:
            parts = shlex.split(m.group(1))
            return parts[0] if len(parts) == 1 else m.group(1)
        except ValueError:
            return m.group(1).strip("'\"")
    return cmd


def command_kind(cmd):
    """scout for read-only shell commands, channel for anything that builds, runs or changes things."""
    bare = re.sub(r"'[^']*'|\"[^\"]*\"", "''", unwrap(cmd))     # pipes inside quotes are not pipes
    words = [w.strip() for w in re.split(r"[;&|]+", bare) if w.strip()]
    return "scout" if words and all(READ_ONLY.match(w) for w in words) else "channel"


class ClaudeAdapter:
    def __init__(self, agent="claude-a"):
        self.agent, self.pending, self.ended, self.session_id, self.final = agent, {}, False, None, ""
        self.last_test_fail = False

    def feed(self, t, ref, o):
        if self.ended:                       # a plugin appends a 2nd init + empty result after the real end
            return []
        A, out = self.agent, []
        typ = o.get("type")
        if typ == "system" and o.get("subtype") == "init":
            self.session_id = o.get("session_id")
        elif typ == "assistant":
            for c in (o.get("message") or {}).get("content") or []:
                ct = c.get("type")
                if ct == "text" and c.get("text", "").strip():
                    self.final = c["text"].strip()
                    out.append(ev(t, A, "chat", summary=self.final, raw_ref=ref))
                elif ct == "thinking":
                    out.append(ev(t, A, "thinking", summary=c.get("thinking", "") or "…", raw_ref=ref))
                elif ct == "tool_use":
                    name, inp = c.get("name", ""), c.get("input") or {}
                    target = inp.get("file_path") or inp.get("path") or inp.get("pattern") or inp.get("url") or ""
                    if name == "TodoWrite":
                        todos = inp.get("todos") or []
                        out.append(ev(t, A, "plan", name, status="ok", raw_ref=ref,
                                      done=sum(1 for x in todos if x.get("status") == "completed"), total=len(todos)))
                        continue
                    if name in SCOUT_TOOLS:
                        kind = "scout"
                    elif name in ATTACK_TOOLS:
                        kind = "attack"
                    elif name == "Bash":
                        target = inp.get("command", "")
                        kind = command_kind(target)
                    else:
                        kind = "channel"
                    self.pending[c.get("id")] = (kind, name, target)
                    out.append(ev(t, A, kind, name, target, "start", raw_ref=ref))
        elif typ == "user":
            for c in (o.get("message") or {}).get("content") or []:
                if not isinstance(c, dict) or c.get("type") != "tool_result" or c.get("tool_use_id") not in self.pending:
                    continue
                kind, name, target = self.pending.pop(c["tool_use_id"])
                body = c.get("content")
                text = body if isinstance(body, str) else " ".join(x.get("text", "") for x in body or [] if isinstance(x, dict))
                tr = test_result(text) if name == "Bash" else None
                if tr:
                    self.last_test_fail = tr[0] == "fail"
                    out.append(ev(t, A, "test", name, target, tr[0], text[-300:], ref, passed=tr[1], failed=tr[2]))
                else:
                    out.append(ev(t, A, kind, name, target, "fail" if c.get("is_error") else "ok", text[-300:], ref))
        elif typ == "result":
            self.ended = True
            ok = not o.get("is_error") and o.get("subtype", "success") == "success"
            self.final = o.get("result") or self.final
            out.append(ev(t, A, "end", status="success" if ok else "failure", summary=self.final, raw_ref=ref,
                          cost=o.get("total_cost_usd")))
        return out


class CodexAdapter:
    def __init__(self, agent="codex"):
        self.agent, self.started, self.ended, self.thread_id, self.final = agent, False, False, None, ""
        self.errored, self.last_test_fail, self.warned = False, False, False

    def feed(self, t, ref, o):
        if self.ended:
            return []
        A, typ, out = self.agent, o.get("type", ""), []
        if typ == "thread.started":
            self.thread_id = o.get("thread_id")
        elif typ == "turn.started":
            self.started = True
        elif typ == "error" or (not self.started and typ == "item.completed" and (o.get("item") or {}).get("type") == "error"):
            if not self.started:             # plugin-config noise before the turn: one neutral warning
                if not self.warned:
                    self.warned = True
                    out.append(ev(t, A, "warning", status="info", summary=o.get("message", "startup warnings"), raw_ref=ref))
            else:
                self.errored = True
                out.append(ev(t, A, "warning", status="fail", summary=o.get("message", ""), raw_ref=ref))
        elif typ in ("item.started", "item.completed"):
            it, done = o.get("item") or {}, typ == "item.completed"
            k = it.get("type")
            if k == "agent_message" and done:
                self.final = it.get("text", "")
                out.append(ev(t, A, "chat", summary=self.final, raw_ref=ref))
            elif k == "reasoning" and done:
                out.append(ev(t, A, "thinking", summary=it.get("text", "") or "…", raw_ref=ref))
            elif k == "command_execution":
                cmd = unwrap(it.get("command", ""))
                if not done:
                    out.append(ev(t, A, command_kind(cmd), "shell", cmd, "start", raw_ref=ref))
                else:
                    text = it.get("aggregated_output", "")
                    tr = test_result(text)
                    if tr:
                        self.last_test_fail = tr[0] == "fail"
                        out.append(ev(t, A, "test", "shell", cmd, tr[0], text[-300:], ref, passed=tr[1], failed=tr[2]))
                    else:
                        out.append(ev(t, A, command_kind(cmd), "shell", cmd,
                                      "ok" if it.get("exit_code", 0) == 0 else "fail", text[-300:], ref))
            elif k == "file_change":
                for ch in it.get("changes") or [{}]:
                    out.append(ev(t, A, "attack", "file_change", ch.get("path", ""),
                                  ("ok" if it.get("status") != "failed" else "fail") if done else "start", raw_ref=ref))
            elif k == "todo_list":
                items = it.get("items") or []
                out.append(ev(t, A, "plan", "todo_list", status="ok", raw_ref=ref,
                              done=sum(1 for x in items if x.get("completed")), total=len(items)))
            elif k == "error" and done:
                self.errored = True
                out.append(ev(t, A, "warning", status="fail", summary=it.get("message", ""), raw_ref=ref))
            elif k in ("web_search", "mcp_tool_call") and not done:
                out.append(ev(t, A, "scout", k, it.get("query") or it.get("tool", ""), "start", raw_ref=ref))
        elif typ in ("turn.completed", "turn.failed"):
            self.ended = True
            bad = typ == "turn.failed" or self.errored or self.last_test_fail
            out.append(ev(t, A, "end", status="failure" if bad else "success",
                          summary=self.final or (o.get("error") or {}).get("message", ""), raw_ref=ref,
                          tokens=(o.get("usage") or {}).get("output_tokens")))
        return out


def adapter_for(first_obj, agent=None):
    codex = str(first_obj.get("type", "")).startswith(("thread.", "turn.", "item.")) or first_obj.get("type") == "error"
    return CodexAdapter(agent or "codex") if codex else ClaudeAdapter(agent or "claude-a")


def replay(path, agent=None):
    """Normalized events of a raw recording ({"t", "line"} per row). No terminal record -> a failure end."""
    rows = [json.loads(l) for l in open(path) if l.strip()]
    events, ad = [], None
    for i, r in enumerate(rows, 1):
        try:
            o = json.loads(r["line"])
        except (ValueError, TypeError):
            continue
        ad = ad or adapter_for(o, agent or r.get("agent"))
        events += ad.feed(r.get("t", 0), i, o)
    if not any(e["type"] == "end" for e in events):
        events.append(ev(rows[-1].get("t", 0) if rows else 0, ad.agent if ad else (agent or "?"), "end",
                         status="failure", summary="The stream stopped without a result (crash, timeout or kill).",
                         raw_ref=len(rows)))
    return events


if __name__ == "__main__":
    agent = sys.argv[sys.argv.index("--agent") + 1] if "--agent" in sys.argv else None
    for e in replay(sys.argv[1], agent):
        print(json.dumps(e))
