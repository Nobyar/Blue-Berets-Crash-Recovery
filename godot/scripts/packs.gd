class_name Packs
extends RefCounted
## Per-map content packs for the web build. The big per-map assets (the FOB/structures model, the bunker model, plant
## placements, the height field) are left out of the main index.pck and exported as map_<id>.pck next to it
## (export_web.sh), so the first download is the game plus one map. A pack is fetched the first time its map is
## chosen and mounted with ProjectSettings.load_resource_pack. Desktop builds and the editor have every file already.

const MARK := "res://data/world_%s.json"

static var loading := {}
static var last_err := ""

## Start fetching a map's pack in the background (the menu calls this for the chosen site), so it is usually there by
## the time the player taps DEPLOY.
static func prefetch(id: String) -> void:
	if not OS.has_feature("web"): return
	# remembered for the next visit: the loading screen starts fetching this map as soon as the game itself is in
	JavaScriptBridge.eval("try { localStorage.setItem('bb_map', '%s') } catch (e) {}" % id, true)
	if have(id): return
	JavaScriptBridge.eval("window.bbFetchPack && window.bbFetchPack('%s')" % id, true)

static func have(id: String) -> bool:
	return FileAccess.file_exists(MARK % id)

## Makes sure map `id` is available; awaits the download on the web. progress(id, fraction) is called while it runs.
## Returns false if the pack could not be fetched (the map then builds without its structures, never crashes).
static func ensure(id: String, host: Node, progress: Callable = Callable()) -> bool:
	if have(id): return true
	if not OS.has_feature("web"): return false
	while loading.get(id, false): await host.get_tree().process_frame
	if have(id): return true
	loading[id] = true
	var ok := await _fetch(id, host, progress)
	loading[id] = false
	return ok

static func _fetch(id: String, host: Node, progress: Callable) -> bool:
	if str(JavaScriptBridge.eval("typeof window.bbFetchPack", true)) == "function":
		return await _fetch_page(id, host, progress)
	return await _fetch_godot(id, host, progress)

## The page's own fetch (web/shell.html bbFetchPack): the browser downloads the pack exactly as it downloaded the game
## and copies it into /tmp in the engine's file system; this mounts it.
static func _fetch_page(id: String, host: Node, progress: Callable) -> bool:
	last_err = ""
	JavaScriptBridge.eval("window.bbFetchPack('%s')" % id, true)
	while true:
		var st = JSON.parse_string(str(JavaScriptBridge.eval("JSON.stringify(window.bbPack['%s'] || {})" % id, true)))
		if not (st is Dictionary): st = {}
		if st.get("done", false): break
		if not st.get("busy", false):
			last_err = str(st.get("err", "no response"))
			push_warning("map pack %s: page fetch failed: %s" % [id, last_err])
			return false
		if progress.is_valid():
			var tot: float = float(st.get("total", 0))
			progress.call(id, float(st.get("got", 0)) / tot if tot > 0 else 0.0)
		await host.get_tree().process_frame
	var path := "/tmp/map_%s.pck" % id
	var ok := ProjectSettings.load_resource_pack(path, true) and have(id)
	print("map pack %s: page fetch, mounted from %s = %s" % [id, path, ok])
	if not ok:
		last_err = "the download arrived but could not be opened"
		JavaScriptBridge.eval("delete window.bbPack['%s']" % id, true)   # fetch it again on the retry
	elif progress.is_valid(): progress.call(id, 1.0)
	return ok

static func _fetch_godot(id: String, host: Node, progress: Callable) -> bool:
	var base: String = str(JavaScriptBridge.eval("location.href.split('?')[0].split('#')[0].replace(/[^\\/]*$/, '')", true))
	# kept in plain memory (/tmp, MEMFS) first: user:// is backed by IndexedDB on the web, which phones (Safari in
	# particular, and private tabs) can refuse or cap; user:// is the fallback
	var paths := ["/tmp/map_%s.pck" % id, "user://map_%s.pck" % id]
	for attempt in 3:
		var req := HTTPRequest.new()
		req.timeout = 0.0   # no overall limit (slow links and slow frames); a stall of 60 s without new bytes cancels instead
		req.download_chunk_size = 1 << 20
		host.add_child(req)
		var err := req.request(base + "map_%s.pck" % id)
		if err != OK: req.queue_free(); continue
		var done := [false, 0, 0, PackedByteArray()]
		req.request_completed.connect(func(r, code, _h, body): done[0] = true; done[1] = r; done[2] = code; done[3] = body)
		var last_b := -1
		var last_t := Time.get_ticks_msec()
		while not done[0]:
			var got_b := req.get_downloaded_bytes()
			if got_b != last_b: last_b = got_b; last_t = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - last_t > 60000:
				req.cancel_request(); done[0] = true; done[1] = HTTPRequest.RESULT_TIMEOUT; break
			if progress.is_valid():
				var total := req.get_body_size()
				progress.call(id, float(got_b) / total if total > 0 else 0.0)
			await host.get_tree().process_frame
		req.queue_free()
		var got: int = (done[3] as PackedByteArray).size()
		var mounted := false
		if done[1] == HTTPRequest.RESULT_SUCCESS and done[2] == 200 and got > 0:
			for path in paths:
				var f := FileAccess.open(path, FileAccess.WRITE)
				if f == null: push_warning("map pack %s: cannot write %s (%s)" % [id, path, error_string(FileAccess.get_open_error())]); continue
				f.store_buffer(done[3]); f.close()
				mounted = ProjectSettings.load_resource_pack(path, true) and have(id)
				print("map pack %s: mounted from %s = %s" % [id, path, mounted])
				if mounted: break
		print("map pack %s: %d bytes, mounted=%s, have=%s" % [id, got, mounted, have(id)])
		if mounted:
			if progress.is_valid(): progress.call(id, 1.0)
			return have(id)
		push_warning("map pack %s: attempt %d failed (result %d, HTTP %d)" % [id, attempt + 1, done[1], done[2]])
		await host.get_tree().create_timer(1.0 + attempt * 2.0).timeout
	last_err = "download failed"
	push_error("could not load map pack " + id)
	return false
