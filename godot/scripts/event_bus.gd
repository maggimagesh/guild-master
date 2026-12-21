class_name EventBus extends Node
## The client's only input. Emits normalized events (schema in ../PLAN.md) from either
##   MOCK: a recorded sessions/*.events.jsonl replayed at its real timing, or
##   LIVE: the Guild backend's SSE stream (http://127.0.0.1:7420/events).
## LIVE today carries only `activity / thinking / message / quest`; anything it cannot prove (test pass/fail,
## exit codes) is reported with status "unknown" so the scene stays neutral.

signal event(e: Dictionary)
signal quest(q: Dictionary)
signal message(m: Dictionary)
signal permission(p: Dictionary)   # a risky command waiting for the Guild Master (tools/guild_gate.py)
signal connection(state: String)   # "connected" | "disconnected" | "mock"
signal turn(quest_id: int, agent: String)   # whose turn it is (typing indicator)

const SCOUT := ["Read", "Grep", "Glob", "LS", "WebFetch", "WebSearch", "NotebookRead"]
const ATTACK := ["Edit", "Write", "MultiEdit", "NotebookEdit"]

var host := "127.0.0.1"
var port := 7420
var mock_queue: Array = []
var mock_clock := 0.0
var http := HTTPClient.new()
var buffer := ""
var state := ""
var retry_at := 0.0
var have_events := false   # the server sends normalized `event`s: then `activity`/`thinking` would be duplicates


## Replay one or more normalized event files in order; each file's clock starts after the previous one ends.
func start_mock(paths: Array, gap := 2.0) -> void:
	var offset := 0.0
	for p in paths:
		var last := 0.0
		for line in FileAccess.get_file_as_string(p).split("\n", false):
			var e: Dictionary = JSON.parse_string(line)
			last = e.t
			e.t = float(e.t) + offset
			mock_queue.append(e)
		offset += last + gap
	_set_state("mock")


func start_live(h := "127.0.0.1", p := 7420) -> void:
	host = h
	port = p
	_connect()


func _connect() -> void:
	http = HTTPClient.new()
	buffer = ""
	http.read_chunk_size = 1024   # SSE lines are small; a big chunk size makes Godot wait to fill it
	if http.connect_to_host(host, port) != OK:
		_set_state("disconnected")
		retry_at = Time.get_ticks_msec() / 1000.0 + 3.0


func _set_state(s: String) -> void:
	if s != state:
		state = s
		connection.emit(s)


func _process(dt: float) -> void:
	if state == "mock":
		mock_clock += dt
		while mock_queue.size() and mock_queue[0].t <= mock_clock:
			event.emit(mock_queue.pop_front())
		return
	if host == "" or (state == "disconnected" and Time.get_ticks_msec() / 1000.0 < retry_at):
		return
	if state == "disconnected" and http.get_status() in [HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR]:
		_connect()
	http.poll()
	match http.get_status():
		HTTPClient.STATUS_CONNECTED:
			if state != "connected":
				http.request(HTTPClient.METHOD_GET, "/events", ["Accept: text/event-stream"])
				_set_state("connected")
		HTTPClient.STATUS_BODY:
			var chunk := http.read_response_body_chunk()
			if chunk.size():
				buffer += chunk.get_string_from_utf8()
				_drain()
		HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_RESOLVE:
			if state != "disconnected" or retry_at < Time.get_ticks_msec() / 1000.0:
				_set_state("disconnected")
				retry_at = Time.get_ticks_msec() / 1000.0 + 3.0
				http.close()


func _drain() -> void:
	while "\n\n" in buffer:
		var cut := buffer.find("\n\n")
		var block := buffer.substr(0, cut)
		buffer = buffer.substr(cut + 2)
		for line in block.split("\n"):
			if line.begins_with("data: "):
				var d = JSON.parse_string(line.substr(6))
				if d is Dictionary: _live(d)


## Backend SSE → normalized events. Only what the backend states; everything else stays "unknown".
func _live(d: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	match d.get("kind"):
		"event":   # already normalized by the backend (adapters.py)
			have_events = true
			event.emit(d.get("event", d))
		"activity" when not have_events:
			var tool: String = d.get("tool", "")
			var type := "thinking" if tool == "think" else "scout" if tool in SCOUT else "attack" if tool in ATTACK \
				else "channel" if tool == "Bash" else "plan" if tool == "TodoWrite" else "tool"
			event.emit({"t": now, "agent": d.get("agent", ""), "type": type, "tool": tool, "target": d.get("detail", ""),
				"status": "start", "summary": d.get("detail", ""), "raw_ref": "live", "quest_id": d.get("quest_id")})
		"thinking":
			if d.get("agent") and not have_events:
				event.emit({"t": now, "agent": d.agent, "type": "thinking", "tool": "", "target": "", "status": "start",
					"summary": "", "raw_ref": "live", "quest_id": d.get("quest_id")})
		"message":
			message.emit(d.get("message", {}))
		"permission":
			permission.emit(d)
		"quest":
			quest.emit(d.get("quest", {}))
		"turn":
			turn.emit(int(d.get("quest_id", 0)), String(d.get("agent", "")))
