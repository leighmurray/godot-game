extends Node
## Plays the music. The menu tune and the challenge tune come with the game. Each course has a tune of its
## own ("01" to "12"), which on the web is fetched the first time it is needed, so the game starts quickly.
## Until a tune has arrived the previous one plays on.

const PACKED := ["music", "music_fast"]
const FOLDER := "res://music/"          # not packed into the game; the website serves it beside the page

var tunes: Dictionary = {}
var wanted := ""
var playing := ""
var unlocked := false                   # browsers only allow sound after a touch or key press
var _player := AudioStreamPlayer.new()
var _request := HTTPRequest.new()
var _fetching := ""
var _failed: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player.volume_db = -13.0
	add_child(_player)
	add_child(_request)
	_request.request_completed.connect(_on_fetched)
	for tune in PACKED:
		_keep(tune, load("res://assets/%s.ogg" % tune) as AudioStreamOggVorbis)


func unlock() -> void:
	unlocked = true
	_update()


func play(tune: String) -> void:
	wanted = tune
	_update()


func _update() -> void:
	if not tunes.has(wanted):
		_fetch(wanted)
	elif wanted.is_valid_int() and int(wanted) < 12:   # have the next course's tune ready in time
		_fetch("%02d" % (int(wanted) + 1))
	if not unlocked:
		return
	var tune := wanted
	if not tunes.has(tune):
		if playing != "" and not _failed.has(tune):
			return
		tune = PACKED[0]
	if tune != playing:
		playing = tune
		_player.stream = tunes[tune]
		_player.play()


func _keep(tune: String, stream: AudioStreamOggVorbis) -> void:
	stream.loop = true
	tunes[tune] = stream


func _fetch(tune: String) -> void:
	if tunes.has(tune) or _fetching != "" or _failed.has(tune):
		return
	if not OS.has_feature("web"):
		var stream := AudioStreamOggVorbis.load_from_file(FOLDER + tune + ".ogg")
		if stream != null:
			_keep(tune, stream)
		return
	_fetching = tune
	var version := FileAccess.get_file_as_string("res://version.txt").strip_edges()
	var address := str(JavaScriptBridge.eval("new URL('music/%s.ogg?v=%s', location.href).href" % [tune, version]))
	if _request.request(address) != OK:
		_fetching = ""
		_failed.append(tune)


func _on_fetched(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var tune := _fetching
	_fetching = ""
	var stream: AudioStreamOggVorbis = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		stream = AudioStreamOggVorbis.load_from_buffer(body)
	if stream != null:
		_keep(tune, stream)
	else:
		_failed.append(tune)
	_update()
