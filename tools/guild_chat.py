#!/usr/bin/env python3
"""guildmaster --terminal: the party chat in your terminal, like a messenger. Stdlib only.

Type to talk to the whole party; "@yukari ..." talks to one adventurer. Commands:
  /new                post a quest (asks title, details, party)      /quests      recent quests
  /follow N           follow quest N                                 /approve     approve the result
  /reject [why]       reject (empty = undo every change)             /halt        stop the party now
  /allow  /deny       answer a permission request                    /quit        leave (the party keeps going)
"""
import json, os, readline, shutil, sys, textwrap, threading, time, urllib.error, urllib.request

PORT = int(os.environ.get("GUILD_PORT", "7420"))
BASE = f"http://127.0.0.1:{PORT}"
REPO = os.environ.get("GUILD_REPO") or os.getcwd()
NAMES = {"claude-a": "Seraphine", "claude-b": "Yukari", "codex": "Rinka", "master": "You", "system": "Guild"}
ALIAS = {"seraphine": "claude-a", "yukari": "claude-b", "rinka": "codex", "all": "all"}
COL = {"claude-a": "38;5;210", "claude-b": "38;5;183", "codex": "38;5;79", "master": "38;5;222", "system": "38;5;245"}
STATE = {"in_progress": "on the hunt", "awaiting_master": "needs you", "awaiting_permission": "permission needed",
         "awaiting_approval": "awaiting your approval: /approve or /reject [why]", "approved": "approved",
         "rejected": "rejected", "failed": "failed: tell them what to do differently, or /quests"}
NO_PROXY = urllib.request.build_opener(urllib.request.ProxyHandler({}))
quest = {"id": None, "state": ""}
perm = {}
out_lock = threading.Lock()


def api(path, body=None):
    req = urllib.request.Request(BASE + path, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Content-Type": "application/json"})
    try:
        with NO_PROXY.open(req, timeout=15) as r:
            return json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        try:
            why = json.loads(e.read()).get("error", "")
        except ValueError:
            why = ""
        return {"error": f"HTTP {e.code} {why}".strip()}
    except OSError as e:
        return {"error": f"the Guild server is not reachable on port {PORT} ({e})"}


def c(code, s):
    return f"\033[{code}m{s}\033[0m" if sys.stdout.isatty() else s


def show(text):
    """Print above the input line and redraw what the user was typing."""
    with out_lock:
        buf = readline.get_line_buffer()
        sys.stdout.write("\r\033[K" + text + "\n" + PROMPT + buf)
        sys.stdout.flush()


def bubble(m):
    w = shutil.get_terminal_size().columns
    s = m.get("sender", "system")
    to = m.get("to_", "all")
    head = c(COL.get(s, "0") + ";1", NAMES.get(s, s)) + (c("2", f" → {NAMES.get(to, to)}") if to not in ("all", "") else "")
    intent = m.get("intent", "")
    if intent in ("question", "done", "blocked"):
        head += " " + c({"question": "33", "done": "32", "blocked": "31"}[intent], f"[{intent}]")
    stamp = c("2", time.strftime("%H:%M", time.localtime(m.get("ts", time.time()))))
    width = min(70, w - 8)
    body = "\n".join(textwrap.fill(p, width) for p in str(m.get("body", "")).splitlines() or [""])
    pad = " " * (w - width - 4) if s == "master" else "  "
    show("\n".join([pad + head + "  " + stamp] + [pad + c(COL.get(s, "0"), "│ ") + line for line in body.splitlines()]))


def on_event(kind, d):
    if kind == "message" and d["message"]["quest_id"] == quest["id"]:
        bubble(d["message"])
    elif kind == "event" and d["event"].get("quest_id") == quest["id"]:
        e = d["event"]
        verb = {"scout": "reads", "attack": "edits", "channel": "runs", "test": "tests", "plan": "plans"}.get(e["type"])
        if verb and e.get("status") == "start":
            t = os.path.basename(e["target"]) if e["type"] in ("scout", "attack") else e["target"][:60]
            show(c("2", f"    {NAMES.get(e['agent'], e['agent'])} {verb} {t}"))
    elif kind == "turn" and d.get("quest_id") == quest["id"]:
        show(c("2;3", f"    {NAMES.get(d['agent'], d['agent'])} is working…"))
    elif kind == "quest" and d["quest"]["id"] == quest["id"]:
        st = d["quest"]["state"]
        if st != quest["state"]:
            quest["state"] = st
            show(c("1;33", f"  ── {STATE.get(st, st)} ──"))
    elif kind == "permission" and d["permission"]["quest_id"] == quest["id"] and not d["permission"].get("decision"):
        perm.update(d["permission"])
        show(c("1;31", f"  ⚠ {NAMES.get(perm['agent'], perm['agent'])} wants to run: {perm['command']}") + "  → /allow or /deny")


def listen():
    while True:
        try:
            with NO_PROXY.open(BASE + "/events", timeout=60) as r:
                for raw in r:
                    line = raw.decode().strip()
                    if line.startswith("data:"):
                        d = json.loads(line[5:])
                        on_event(d.get("kind"), d)
        except Exception:   # server restarted / keep-alive timeout: reconnect quietly
            time.sleep(2)


def follow(qid):
    r = api(f"/api/quests/{qid}")
    if "error" in r:
        return show(c("31", r["error"]))
    quest.update(id=r["quest"]["id"], state=r["quest"]["state"])
    names = ", ".join(f"{NAMES[p]} ({r['quest']['providers'].get(p, '')})" for p in r["quest"]["party"])
    show(c("1", f"\n  Quest #{qid}: {r['quest']['title']}") + c("2", f"\n  {names} · {r['quest']['repo']}"))
    for m in r["messages"]:
        bubble(m)
    show(c("1;33", f"  ── {STATE.get(quest['state'], quest['state'])} ──"))


def new_quest():
    title = input("  Quest title: ").strip()
    if not title:
        return
    body = input("  Details (optional): ").strip()
    party = input("  Party [seraphine,yukari] (add rinka for Codex): ").strip().lower() or "seraphine,yukari"
    ids = [ALIAS[p.strip()] for p in party.split(",") if p.strip() in ALIAS and p.strip() != "all"]
    r = api("/api/quests", {"title": title, "body": body, "repo": REPO, "party": ids})
    if "error" in r:
        return show(c("31", "  " + r["error"]))
    follow(r["id"])


def quests():
    for q in api("/api/quests") or []:
        if isinstance(q, dict):
            show(f"  #{q['id']:<4} {q['state']:<20} {q['title'][:50]}  " + c("2", os.path.basename(q["repo"])))


PROMPT = c("38;5;222", "you ▸ ")


def main():
    agents = api("/api/agents")
    if "error" in agents:
        sys.exit("guildmaster: " + agents["error"])
    print(c("1;38;5;222", "⚔  Guild Master — party chat") + c("2", f"   folder: {REPO}   (/new, /quests, /help)"))
    threading.Thread(target=listen, daemon=True).start()
    active = [q for q in api("/api/quests") or [] if isinstance(q, dict) and q["repo"] == REPO
              and q["state"] not in ("approved", "rejected")]
    if active:
        follow(active[0]["id"])
    else:
        print(c("2", "  No open quest for this folder. /new to post one."))
    while True:
        try:
            line = input(PROMPT).strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return
        if not line:
            continue
        cmd, _, rest = line.partition(" ")
        q = quest["id"]
        if cmd in ("/quit", "/exit"):
            return
        elif cmd == "/help":
            print(__doc__)
        elif cmd == "/new":
            new_quest()
        elif cmd == "/quests":
            quests()
        elif cmd == "/follow" and rest.isdigit():
            follow(int(rest))
        elif q is None:
            show(c("31", "  No quest followed: /new or /follow N"))
        elif cmd in ("/approve", "/halt"):
            r = api(f"/api/quests/{q}/{cmd[1:]}", {})
            show(c("31", r["error"]) if "error" in r else c("2", f"  {cmd[1:]} sent"))
        elif cmd == "/reject":
            api(f"/api/quests/{q}/reject", {"text": rest})
        elif cmd in ("/allow", "/deny") and perm:
            api(f"/api/quests/{q}/permission/{perm['id']}/decide", {"decision": cmd[1:]})
            perm.clear()
        else:
            to = "all"
            if line.startswith("@"):
                who, _, line = line[1:].partition(" ")
                to = ALIAS.get(who.lower(), "all")
            r = api(f"/api/quests/{q}/say", {"text": line, "to": to})
            if "error" in r:
                show(c("31", "  " + r["error"]))


if __name__ == "__main__":
    main()
