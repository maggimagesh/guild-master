class_name Api extends Node
## The client's only way to change anything: small JSON requests to the Guild server (guild.py).

var base := "http://127.0.0.1:7420"


func _init(host := "127.0.0.1", port := 7420) -> void:
	base = "http://%s:%d" % [host, port]


## cb(code: int, data: Variant) — code 0 means the request never reached the server.
func call_api(method: String, path: String, body: Variant = null, cb := Callable()) -> void:
	var r := HTTPRequest.new()
	r.timeout = 15.0
	add_child(r)
	r.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, b: PackedByteArray):
		var d: Variant = JSON.parse_string(b.get_string_from_utf8()) if b.size() else null
		if cb.is_valid(): cb.call(code if result == HTTPRequest.RESULT_SUCCESS else 0, d)
		r.queue_free())
	var err := r.request(base + path, ["Content-Type: application/json"],
		HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET, JSON.stringify(body) if body != null else "")
	if err != OK and cb.is_valid(): cb.call(0, null)


func get_json(path: String, cb := Callable()) -> void:
	call_api("GET", path, null, cb)


func post(path: String, body: Variant = {}, cb := Callable()) -> void:
	call_api("POST", path, body, cb)


## JSON numbers arrive as floats: "/api/quests/1.0/say" was a real bug. Always format ids through this.
static func qid(id: Variant) -> String:
	return str(int(id))
