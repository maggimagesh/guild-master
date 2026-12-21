extends SceneTree
## godot --headless --path godot -s res://tests/risky_test.gd   — the risky-command pattern flags only destructive commands.
func _init() -> void:
	var rx := RegEx.create_from_string("(?i)" + Director.RISKY)
	var bad := ["rm -rf build", "rm -fr /tmp/x", "git push --force origin main", "git push -f", "git reset --hard HEAD~3", "DROP TABLE users;", "chmod -R 777 /srv"]
	var ok := ["rm notes.txt", "git push origin main", "git reset HEAD file", "python3 -m pytest", "grep -rf patterns.txt .", "echo dropped"]
	var fails := bad.filter(func(c): return rx.search(c) == null) + ok.filter(func(c): return rx.search(c) != null)
	print("RISKY " + ("PASS" if fails.is_empty() else "FAIL: " + str(fails)))
	quit(0 if fails.is_empty() else 1)
