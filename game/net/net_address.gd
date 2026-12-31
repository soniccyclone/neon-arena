class_name NetAddress
extends RefCounted
## Where a host is, as a player types it: `192.168.1.20`, `play.example.org`, either with `:24680` behind it, `2001:db8::5`, or `[2001:db8::5]:24680`.

const LONGEST: int = 260

## An IP address or a host name, without brackets.
var host: String = ""
var port: int = 0


## Null if it cannot be an address.
static func parse(text: String, default_port: int) -> NetAddress:
	var typed: String = text.strip_edges()
	var found: NetAddress = NetAddress.new()
	found.host = typed
	found.port = default_port
	var port_text: String = ""
	if typed.length() > LONGEST:
		return null
	if typed.begins_with("["):
		var end: int = typed.find("]")
		found.host = typed.substr(1, end - 1) if end > 0 else ""
		port_text = typed.substr(end + 1)
		if not found.host.contains(":") or not (port_text.is_empty() or port_text.begins_with(":")):
			return null
		port_text = port_text.trim_prefix(":") if port_text != ":" else "none"
	elif typed.count(":") == 1:
		found.host = typed.get_slice(":", 0)
		port_text = typed.get_slice(":", 1) if not typed.ends_with(":") else "none"
	if not port_text.is_empty():
		found.port = port_text.to_int() if port_text.is_valid_int() else 0
	return found if found.port > 0 and found.port < 65536 and (found.is_ip() or _is_name(found.host)) else null


func is_ip() -> bool:
	return host.is_valid_ip_address()


## As it is typed.
func get_text() -> String:
	return "[%s]:%d" % [host, port] if host.contains(":") else "%s:%d" % [host, port]


## Letters, digits, `-`, `_` and dots, and not a number with a part missing, which would be looked up as something else.
static func _is_name(text: String) -> bool:
	var letters: bool = false
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		var letter: bool = (c >= 97 and c <= 122) or (c >= 65 and c <= 90)
		letters = letters or letter
		if not (letter or (c >= 48 and c <= 57) or c == 45 or c == 46 or c == 95):
			return false
	return letters and not text.begins_with(".") and not text.begins_with("-") and not text.contains("..")
