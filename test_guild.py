import os, tempfile
os.environ["GUILD_DATA"] = tempfile.mkdtemp()
from guild import parse_reply, next_speaker, quest_finished

assert parse_reply("Hmph!\nto: @codex\nintent: review\nbody: fix auth.py:42\nplease") == ("codex", "review", "fix auth.py:42\nplease")
assert parse_reply("**to:** all\n**intent:** DONE\n**body:** shipped") == ("all", "done", "shipped")
assert parse_reply("just chatter") == ("all", "propose", "just chatter")
assert parse_reply("to: x\nintent: dance\nbody: hi")[1] == "propose"

party = ["claude-a", "codex"]
assert next_speaker(party, "claude-a", "codex") == "codex"
assert next_speaker(party, "claude-a", "all") == "codex"
assert next_speaker(party, "codex", "codex") == "claude-a"        # can't address self
assert next_speaker(party, "codex", "claude-b") == "claude-a"     # not in party -> rotation
assert next_speaker(party, "codex", "master") is None
assert next_speaker(party, "master", "all") == "claude-a"

m = lambda s, i: {"sender": s, "intent": i}
assert quest_finished([m("claude-a", "done"), m("master", "propose"), m("codex", "done")])
assert not quest_finished([m("claude-a", "done"), m("claude-a", "done")])
assert not quest_finished([m("claude-a", "propose"), m("codex", "done")])
print("ok")
