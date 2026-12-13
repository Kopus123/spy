extends Node
## OrderTalk: what you call out to the foreman, in Korean. One flow for every job: pick the verb (the right one shuffled in with
## wrong ones), then the ending. To workers it's -아라/-어라: a too-polite ending (-세요, -십시오) confuses them, costs a fine and
## nothing gets done. A wrong verb gets done as said. What the right order does, and what it costs, is up to whoever asked
## (the groundworks, the building): heard(v, lines) runs only when the ending was right, and adds the foreman's answer to lines.

signal given                                # an order was called out (something to save)

const YOU := "나 · you"
const F := "십장 · the foreman"
const Treasury = preload("res://missions/fortress/treasury.gd")
const Notes = preload("res://missions/fortress/notes.gd")
const TalkBox = preload("res://gui/talk_box.gd")
var box: TalkBox
var S: Dictionary                           # site.json: the prompts, the endings, the foreman's answers, the glosses
var treasury: Treasury
var notes: Notes
var endings_right := 0                      # right endings in a row: once you've got it (LEARNED), the endings' English labels go (a wrong one brings them back)
const LEARNED := 3


func setup(talk_box: TalkBox, lines: Dictionary, money: Treasury, site_notes: Notes) -> void:
	box = talk_box; S = lines; treasury = money; notes = site_notes


func ask(job: Dictionary, frame: String, heard: Callable) -> void:   # job: {right, wrong} from site.json; frame: "성벽을 ___"
	var verbs: Array = [job.right.duplicate()]; verbs[0].right = true
	for w in job.wrong: verbs.append(w)
	verbs.shuffle()
	box.choose(YOU, frame, String(job.get("ask", S.ask_verb)), verbs.map(func(v): return [v.stem + "\n" + v.en, v]), S.gloss, func(v: Dictionary):
		var forms := [0, 1, 2]; forms.shuffle()
		var labels := endings_right < LEARNED   # (the user: the labels give the answer away once it's learned)
		box.choose(YOU, frame.replace("___", "___  (" + v.en + ")"), S.ask_ending if labels else S.ask_ending_learned, forms.map(func(f): return [v.forms[f] + ("\n" + S.endings_en[f] if labels else ""), f]), S.gloss, func(f: int): _give(frame, v, f, heard)))


func _give(frame: String, v: Dictionary, f: int, heard: Callable) -> void:   # you call it out; how it lands
	given.emit()
	var lines: Array = [{"who": YOU, "ko": frame.replace("___", v.forms[f]) + "!"}]
	endings_right = endings_right + 1 if f == 0 else 0
	if f != 0:   # -세요 / -십시오 to workers: they don't know what to do with it
		treasury.pay(int(S.confused_cost), true); lines.append({"who": F, "ko": S.confused})
		notes.announce("They didn't follow: %s is too polite for workers (use -아라/-어라). −%d냥, nothing done." % [v.forms[f], int(S.confused_cost)], true)
	else:
		heard.call(v, lines)
	box.say(lines, "", S.gloss, Callable())


func to_save() -> Dictionary:
	return {"order_talk": {"endings_right": endings_right}}


func from_save(sv: Dictionary) -> void:
	endings_right = int(sv.get("order_talk", {}).get("endings_right", 0))


func can_pay(cost: int, lines: Array) -> bool:   # wages (money, and part in rice): if not, the foreman says so and a note says how short you are
	if treasury.can_afford(cost) and not treasury.can_pay_wages(cost):
		lines.append({"who": F, "ko": S.broke}); notes.announce("Not enough rice: part of the wages is paid in rice, %d 섬, and you have %d. Buy rice (쌀 사기)." % [treasury.rice_for(cost), treasury.rice()], true)
		return false
	if treasury.can_afford(cost): return true
	lines.append({"who": F, "ko": S.broke}); notes.announce("Not enough money: that costs %s냥, you have %s냥." % [Treasury.fmt(cost), Treasury.fmt(treasury.money())], true)
	return false


func wrong_word(v: Dictionary, wasted: int, lines: Array, after := "") -> void:   # the wrong job, done properly: the wages are gone
	treasury.pay(wasted, true); lines.append({"who": F, "ko": v.says})   # (no "yes sir, right away" first: he's reporting what they did)
	notes.announce("Wrong word: %s means \"%s\", so that's what they did. −%s냥 in wages wasted%s." % [v.stem, v.en, Treasury.fmt(wasted), after], true)
