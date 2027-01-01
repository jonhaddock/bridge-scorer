class_name Score
## Reads what the scorer types for one result and works out the bridge score.
## Scores are always from North-South's point of view.

const VUL := ["None", "NS", "EW", "All", "NS", "EW", "All", "None",
	"EW", "All", "None", "NS", "All", "None", "NS", "EW"]

static var _contract_re: RegEx
static var _adjust_re: RegEx
static var _possible := {}

static func dealer(board: int) -> String:
	return ["North", "East", "South", "West"][(board - 1) % 4]

static func vulnerability(board: int) -> String:
	return VUL[(board - 1) % 16]

static func is_vulnerable(board: int, side: String) -> bool:
	var v := vulnerability(board)
	return v == "All" or v == side

## Points to the declaring side. over is tricks made relative to the contract.
static func contract_score(level: int, strain: String, doubled: int, over: int, vul: bool) -> int:
	if over < 0:
		var down := -over
		if doubled == 0:
			return -down * (100 if vul else 50)
		var pts := 0
		for i in range(1, down + 1):
			if vul:
				pts += 200 if i == 1 else 300
			else:
				pts += 100 if i == 1 else (200 if i <= 3 else 300)
		return -pts * (2 if doubled == 2 else 1)
	var per := 20 if strain in ["C", "D"] else 30
	var trick := level * per + (10 if strain == "NT" else 0)
	trick *= [1, 2, 4][doubled]
	var total := trick
	if trick >= 100:
		total += 500 if vul else 300
	else:
		total += 50
	if level == 6:
		total += 750 if vul else 500
	elif level == 7:
		total += 1500 if vul else 1000
	if doubled == 0:
		total += over * per
	else:
		total += over * (200 if vul else 100) * doubled + 50 * doubled
	return total

## Every NS score that can really happen on this board, to catch typing slips.
static func possible_scores(board: int) -> Dictionary:
	var v := vulnerability(board)
	if _possible.has(v):
		return _possible[v]
	var out := {0: true}
	for side in ["NS", "EW"]:
		var vul := is_vulnerable(board, side)
		for level in range(1, 8):
			for strain in ["C", "H", "NT"]:
				for dbl in 3:
					for over in range(-(level + 6), 8 - level):
						var s := contract_score(level, strain, dbl, over, vul)
						out[s if side == "NS" else -s] = true
	_possible[v] = out
	return out

## Returns {kind, ...}. kind is one of:
##   "empty", "error" (msg), "score" (ns, label), "adjusted" (ns_pct, ew_pct), "not_played"
static func parse(raw: String, board: int) -> Dictionary:
	if _contract_re == null:
		_contract_re = RegEx.create_from_string("^([1-7])(NT|[CDHSN])(XX|X|\\*\\*|\\*)?([NSEW])(=|[+-]?[0-9]+)?$")
		_adjust_re = RegEx.create_from_string("^A([0-9]{1,3})[/-]([0-9]{1,3})$")
	var t := raw.to_upper().replace(" ", "")
	if t == "":
		return {"kind": "empty"}
	if t in ["P", "PASS", "AP", "PASSED", "PASSOUT", "0"]:
		return {"kind": "score", "ns": 0, "label": "Passed out"}
	if t in ["NP", "NOTPLAYED"]:
		return {"kind": "not_played", "label": "Not played"}
	var a := _adjust_re.search(t)
	if a:
		var n := int(a.get_string(1))
		var e := int(a.get_string(2))
		if n > 100 or e > 100:
			return _err("Percentages can't be over 100")
		return {"kind": "adjusted", "ns_pct": n, "ew_pct": e, "label": "Adjusted %d%% / %d%%" % [n, e]}
	var m := _contract_re.search(t)
	if m:
		var level := int(m.get_string(1))
		var strain := m.get_string(2)
		if strain == "N":
			strain = "NT"
		var dbl := m.get_string(3).length()
		var by := m.get_string(4)
		var res := m.get_string(5)
		if res == "":
			return _err("Add the result: =, +1, -1 or tricks made")
		# With a sign it is relative to the contract; without one it is the total tricks made.
		var over := 0
		if res != "=":
			over = int(res) if res[0] in "+-" else int(res) - (level + 6)
		if over > 7 - level:
			return _err("That is more than 13 tricks")
		if over < -(level + 6):
			return _err("That is fewer than 0 tricks")
		var side := "NS" if by in ["N", "S"] else "EW"
		var s := contract_score(level, strain, dbl, over, is_vulnerable(board, side))
		var res_txt := "=" if over == 0 else ("%+d" % over)
		return {"kind": "score", "ns": s if side == "NS" else -s,
			"label": "%d%s%s by %s %s" % [level, strain, "x".repeat(dbl), by, res_txt]}
	if t.trim_prefix("+").trim_prefix("-").is_valid_int() and not t.begins_with("+-") and not t.begins_with("-+"):
		var v := int(t)
		if not possible_scores(board).has(v):
			return _err("%s isn't a possible score on this board" % t)
		return {"kind": "score", "ns": v, "label": ""}
	return _err("Not recognised")

static func _err(msg: String) -> Dictionary:
	return {"kind": "error", "msg": msg}
