class_name RemoteControl
extends Node

## CSP's companion mode: a phone on the local network opens shortcut buttons served from here.
## Nothing leaves the network; the address carries a random key.

signal action_requested(action: String)

const PORT := 8765

var key := ""
var buttons: Array = []  # [action, label] for the page
var _server: TCPServer
var _peers: Array[StreamPeerTCP] = []


func start(actions: Array) -> bool:
	buttons = actions
	if _server and _server.is_listening():
		return true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	key = "%06d" % rng.randi_range(0, 999999)
	_server = TCPServer.new()
	if _server.listen(PORT) != OK:
		_server = null
		return false
	return true


func stop() -> void:
	if _server:
		_server.stop()
	_server = null
	_peers.clear()


func is_running() -> bool:
	return _server != null and _server.is_listening()


## The addresses a phone can reach, the home Wi-Fi's first (the QR code shows that one).
func urls() -> PackedStringArray:
	var found: Array = []
	for face: Dictionary in IP.get_local_interfaces():
		var virtual := str(face.get("name", "")).begins_with("virbr")  # a virtual machines' bridge goes last
		for ip: String in face.get("addresses", []):
			var home := ip.begins_with("192.168.")
			var rank := 0 if home and not virtual else 1 if ip.begins_with("10.") \
					else 2 if ip.begins_with("172.") and int(ip.split(".")[1]) in range(16, 32) else 3 if home else -1
			if rank >= 0:
				found.append([rank, ip])
	found.sort()
	var out := PackedStringArray()
	for f in found:
		out.append("http://%s:%d/?k=%s" % [f[1], PORT, key])
	return out


func _process(_delta: float) -> void:
	if _server == null:
		return
	while _server.is_connection_available():
		_peers.append(_server.take_connection())
	for peer in _peers.duplicate():
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_peers.erase(peer)
			continue
		if peer.get_available_bytes() > 0:
			var head: String = peer.get_utf8_string(peer.get_available_bytes())
			_answer(peer, head.get_slice("\r\n", 0).get_slice(" ", 1))
			peer.disconnect_from_host()
			_peers.erase(peer)


func _answer(peer: StreamPeerTCP, target: String) -> void:
	var path := target.get_slice("?", 0)
	var query := target.get_slice("?", 1) if "?" in target else ""
	if not ("k=" + key) in query.split("&"):
		_send(peer, "403 Forbidden", "text/plain", "Wrong key: open the address Pawlette shows.".to_utf8_buffer())
		return
	if path.begins_with("/a/"):
		var action := path.substr(3).uri_decode()
		if buttons.any(func(b: Array) -> bool: return b[0] == action):
			action_requested.emit(action)
			_send(peer, "204 No Content", "text/plain", PackedByteArray())
		else:
			_send(peer, "404 Not Found", "text/plain", PackedByteArray())
		return
	_send(peer, "200 OK", "text/html; charset=utf-8", _page().to_utf8_buffer())


func _send(peer: StreamPeerTCP, status: String, kind: String, body: PackedByteArray) -> void:
	var head: String = "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [status, kind, body.size()]
	peer.put_data(head.to_utf8_buffer())
	if not body.is_empty():
		peer.put_data(body)


func _page() -> String:
	var cells := ""
	for b: Array in buttons:
		cells += '<button data-a="%s">%s</button>' % [String(b[0]).uri_encode(), String(b[1]).xml_escape()]
	return """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,user-scalable=no">
<title>Pawlette remote</title><style>
:root{color-scheme:light dark;--bg:#f3f1ec;--key:#e9e6e0;--ink:#1d2030;--hit:#3d6cf0}
@media(prefers-color-scheme:dark){:root{--bg:#1c1d22;--key:#2c2e36;--ink:#ece9e2}}
body{margin:0;background:var(--bg);color:var(--ink);font:600 17px system-ui,sans-serif;-webkit-user-select:none;user-select:none}
header{padding:12px 16px 4px;font-size:13px;opacity:.6}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(110px,1fr));gap:10px;padding:10px 16px 24px}
button{min-height:76px;border:0;border-radius:14px;background:var(--key);color:inherit;font:inherit;touch-action:manipulation}
button.hit{background:var(--hit);color:#fff}
</style></head><body><header>Pawlette · tap to send</header><main>%s</main><script>
const k=new URLSearchParams(location.search).get('k');
document.querySelectorAll('button').forEach(b=>b.addEventListener('pointerdown',e=>{e.preventDefault();
b.classList.add('hit');setTimeout(()=>b.classList.remove('hit'),140);
fetch('/a/'+b.dataset.a+'?k='+k,{method:'POST'}).catch(()=>{});}));
</script></body></html>""" % cells
