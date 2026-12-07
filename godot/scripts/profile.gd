class_name Profile
extends RefCounted
## Service record (port of src/07p_profile.js): local callsign profiles with an optional PIN and a saved history of
## sorties. Stored in user://profiles.json (IndexedDB on the web build, a file on desktop). There is no server, so the
## PIN only stops someone on the same computer switching to your record by accident; it is not real security.
## Rounds played while nobody is signed in go to the guest record and move into the first profile created.

const PATH := "user://profiles.json"
const MAX := 500

static var db: Dictionary = {}
static var path := PATH

static func load_db() -> Dictionary:
	if not db.is_empty(): return db
	var d = null
	if FileAccess.file_exists(path): d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary) or not d.has("users"): d = {"v": 1, "current": null, "users": {}, "guest": []}
	if not (d.get("guest") is Array): d.guest = []
	if not (d.get("users") is Dictionary): d.users = {}
	for k in d.users.keys():
		var u = d.users[k]
		if not (u is Dictionary) or not (u.get("name") is String): d.users.erase(k); continue
		if not (u.get("pin") is String): u.pin = ""
		u.rounds = _clean(u.get("rounds"))
	d.guest = _clean(d.guest)
	if d.get("current") != null and not d.users.has(d.current): d.current = null
	db = d
	return db

## Keeps only well-formed sortie rows (a hand-edited or older file can't break the record page).
static func _clean(rs) -> Array:
	if not (rs is Array): return []
	var need := ["outcome", "map", "species", "time", "shots", "hits"]
	var out := []
	for r in rs:
		if not (r is Dictionary): continue
		var ok := true
		for k in need: if not r.has(k): ok = false
		if ok and Core.SPECIES.has(r.species): out.append(r)
	return out

static func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(db))
	return true

static func key(name: String) -> String:
	return name.strip_edges().to_lower()

## FNV-1a with the same salt as the JS game, so a record's PIN hash means the same thing in both.
static func hash_pin(s: String) -> String:
	var h := 0x811c9dc5
	for ch in ("bb:" + s).to_utf8_buffer():
		h = ((h ^ ch) * 0x01000193) & 0xffffffff
	return "%x" % h

static func user():
	var d := load_db()
	return d.users[d.current] if d.current != null else null

static func rounds() -> Array:
	var u = user()
	return u.rounds if u != null else load_db().guest

static func valid_name(n: String) -> bool:
	var re := RegEx.create_from_string("^[A-Za-z0-9 _.\\-]{2,20}$")
	return re.search(n.strip_edges()) != null

## Create (or sign in to) a profile. Returns "" on success, else the reason.
static func login(name: String, pin: String, create: bool) -> String:
	var d := load_db()
	var k := key(name)
	pin = pin.strip_edges()
	if not valid_name(name): return "Callsign: 2-20 letters, numbers, spaces, - _ ."
	if pin != "" and RegEx.create_from_string("^\\d{4,8}$").search(pin) == null: return "PIN: 4-8 digits, or leave it blank"
	var u = d.users.get(k)
	if create:
		if u != null: return "That callsign is taken on this computer. Sign in instead."
		d.users[k] = {"name": name.strip_edges(), "pin": hash_pin(k + ":" + pin) if pin != "" else "", "created": Time.get_unix_time_from_system(), "rounds": d.guest.duplicate()}
		d.guest = []
	else:
		if u == null: return "No record for that callsign on this computer. Create it first."
		if u.pin != "" and u.pin != hash_pin(k + ":" + pin): return "Wrong PIN"
	d.current = k
	save()
	return ""

static func logout() -> void:
	load_db().current = null; save()

static func delete_current() -> void:
	var d := load_db()
	if d.current == null: return
	d.users.erase(d.current); d.current = null; save()

## One finished or abandoned sortie becomes a history row.
static func record(outcome: String) -> Dictionary:
	var s: Dictionary = G.stats
	if s.is_empty() or s.get("recorded", false): return {}
	var r := {
		"at": Time.get_unix_time_from_system(), "outcome": outcome, "map": Core.map_id, "species": s.species,
		"time": maxi(0, roundi(G.t - s.start)), "shots": s.shots, "hits": s.hits, "killed": s.killed,
		"captured": s.captured, "lost": s.escaped, "casualties": s.casualties, "deaths": s.get("deaths", 0), "phase": G.phase,
	}
	var rs := rounds()
	rs.append(r)
	if rs.size() > MAX: rs = rs.slice(rs.size() - MAX); _set_rounds(rs)
	s.recorded = true
	save()
	return r

static func _set_rounds(rs: Array) -> void:
	var u = user()
	if u != null: u.rounds = rs
	else: load_db().guest = rs

static func fmt_t(t: float) -> String:
	return "%dm %02ds" % [int(t) / 60, int(t) % 60]

static func summary(rs: Array) -> Dictionary:
	var won := rs.filter(func(r): return r.outcome == "complete")
	var sum := func(k: String) -> float: return rs.reduce(func(a, r): return a + float(r.get(k, 0)), 0.0)
	var avg := func(l: Array): return null if l.is_empty() else l.reduce(func(a, r): return a + float(r.time), 0.0) / l.size()
	var best = null
	for r in won: if best == null or r.time < best.time: best = r
	var last10 := won.slice(-10)
	var prev10 := won.slice(-20, -10) if won.size() > 10 else []
	var shots: float = sum.call("shots")
	return {"played": rs.size(), "won": won.size(), "best": best, "avg": avg.call(won),
		"trend": (avg.call(last10) - avg.call(prev10)) if last10.size() > 0 and prev10.size() > 0 else null,
		"acc": sum.call("hits") / shots if shots > 0 else null, "killed": sum.call("killed"), "captured": sum.call("captured"),
		"casualties": sum.call("casualties"), "deaths": sum.call("deaths")}

## Debrief line: where this sortie sits against the player's own record.
static func debrief_note(r: Dictionary) -> String:
	var u = user()
	var rs := rounds()
	var won := rs.filter(func(x): return x.outcome == "complete" and x != r)
	var msg := "Saved to %s (sortie %d)." % [(u.name + "'s service record") if u != null else "the guest record", rs.size()]
	if not won.is_empty():
		var best: float = won.map(func(x): return float(x.time)).min()
		msg += (" New best time — %s faster than your old best." % fmt_t(best - r.time)) if r.time < best else (" Best time %s." % fmt_t(best))
	var with_shots := won.filter(func(x): return x.shots > 0)
	if r.shots > 0 and not with_shots.is_empty():
		var m: float = with_shots.reduce(func(a, x): return a + float(x.hits) / x.shots, 0.0) / with_shots.size()
		msg += " Accuracy %d%% (your average %d%%)." % [roundi(100.0 * r.hits / r.shots), roundi(m * 100)]
	if u == null: msg += " Sign in from the main menu (Service record) to keep these under your callsign."
	return msg

## The service-record page as BBCode: totals, then the latest sorties.
static func page() -> String:
	var u = user()
	var rs := rounds()
	var s := summary(rs)
	var t := "[center][font_size=24][color=#46f59a]SERVICE RECORD[/color][/font_size]\n%s[/center]\n\n" % ((u.name) if u != null else "Guest (not signed in)")
	if rs.is_empty(): return t + "No sorties on record yet."
	t += "Sorties\t\t%d played, %d completed\n" % [s.played, s.won]
	if s.best != null: t += "Best time\t\t%s (%s, %s)\n" % [fmt_t(s.best.time), Core.MAPS.get(s.best.map, {}).get("name", s.best.map), Core.SPECIES[s.best.species].name]
	if s.avg != null: t += "Average time\t%s" % fmt_t(s.avg) + ((" (last ten %s by %s)" % ["faster" if s.trend < 0 else "slower", fmt_t(absf(s.trend))]) if s.trend != null else "") + "\n"
	if s.acc != null: t += "Accuracy\t\t%d%%\n" % roundi(s.acc * 100)
	t += "Killed / captured\t%d / %d\nTeam casualties\t%d\nTimes downed\t%d\n\n[b]Latest sorties[/b]\n" % [s.killed, s.captured, s.casualties, s.deaths]
	for r in rs.slice(-8):
		var when := Time.get_datetime_string_from_unix_time(int(r.at)).substr(0, 16).replace("T", " ")
		t += "%s  %s · %s · %s · %s\n" % [when, Core.MAPS.get(r.map, {}).get("name", r.map), Core.SPECIES[r.species].name, "complete" if r.outcome == "complete" else r.outcome, fmt_t(r.time)]
	return t
