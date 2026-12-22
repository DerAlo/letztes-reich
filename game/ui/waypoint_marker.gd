extends Control
## Wegmarke ins naechste Teilstueck: dezente Raute mit Entfernung, am Bildrand als Richtungspfeil.
## Folgt der Wegpunkt-Route des Levels (get_level_info().waypoints). Level mit eigenen Markern oder
## ohne Route zeigen nichts. Abschaltbar unter Einstellungen -> Spiel.

const LOOKAHEAD := 14.0          # Marke mindestens so weit voraus (m)
const SKIP_LEVELS: Array[String] = ["gunship", "overwatch", "hafen", "spreebogen"]

var player: Player = null
var _level: Node = null
var _route: Array[Vector3] = []
var _idx: int = 0
var _enabled: bool = true
var _shown: bool = false
var _pos := Vector2.ZERO
var _edge := false
var _dist := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var st := get_node_or_null("/root/Settings")
	if st != null:
		_enabled = bool(st.call("get_value", "game/objective_marker", true))
		st.connect("changed", _on_setting)


func _on_setting(key: String, value) -> void:
	if key == "game/objective_marker":
		_enabled = bool(value)


func _find_level() -> Node:
	var n: Node = player
	while n != null and not n.has_method("get_level_info"):
		n = n.get_parent()
	return n


func _load_route() -> void:
	_route.clear()
	_idx = 0
	_level = _find_level()
	if _level == null:
		return
	var script := _level.get_script() as Script
	if script != null and script.resource_path.get_file().get_basename() in SKIP_LEVELS:
		return
	for p: Array in _level.call("get_level_info").get("waypoints", []):
		_route.append(Vector3(p[0], p[1], p[2]))


func _process(_delta: float) -> void:
	_shown = false
	if _enabled and player != null and player.is_inside_tree():
		if _level == null or not is_instance_valid(_level) or _route.is_empty():
			_load_route()
		_update_marker()
	queue_redraw()


func _update_marker() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _route.size() < 2 or not player.is_ancestor_of(cam):
		return
	var me := player.global_position
	# Fortschritt nur vorwaerts und nur um wenige Punkte, damit Schleifen nicht ueberspringen
	for i in range(_idx, mini(_idx + 4, _route.size())):
		if me.distance_to(_route[i]) < 7.0:
			_idx = i + 1
	var t := mini(_idx, _route.size() - 1)
	while t < _route.size() - 1 and me.distance_to(_route[t]) < LOOKAHEAD:
		t += 1
	var target := _route[t] + Vector3.UP * 1.6
	_dist = me.distance_to(_route[t])
	if _dist < 4.0:
		return
	var view := get_viewport().get_visible_rect().size
	var screen := cam.unproject_position(target)
	var behind := cam.is_position_behind(target)
	var margin := view * 0.07
	_edge = behind or screen.x < margin.x or screen.x > view.x - margin.x or screen.y < margin.y or screen.y > view.y - margin.y
	if _edge:
		var local := cam.global_transform.affine_inverse() * target
		var dir := Vector2(local.x, -local.y)
		if behind:
			dir = Vector2(1.0 if local.x >= 0.0 else -1.0, 0.0)
		dir = dir.normalized()
		var half := view * 0.5 - margin
		var s := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		screen = view * 0.5 + dir * s
	_pos = screen / view * size
	_shown = true


func _draw() -> void:
	if not _shown:
		return
	var col := Color(1.0, 0.76, 0.3, 0.85)
	var r := 9.0
	var pts := PackedVector2Array([_pos + Vector2(0, -r), _pos + Vector2(r, 0), _pos + Vector2(0, r), _pos + Vector2(-r, 0), _pos + Vector2(0, -r)])
	draw_polyline(pts, Color(0, 0, 0, 0.5), 4.0, true)
	draw_polyline(pts, col, 2.0, true)
	if not _edge:
		var font := ThemeDB.fallback_font
		var txt := "%d m" % roundi(_dist)
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var at := _pos + Vector2(-w * 0.5, r + 18.0)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.6))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
