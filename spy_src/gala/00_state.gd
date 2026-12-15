extends Node3D
## Feature 2: the gala room. A penthouse party: about nine people mingle, chat, come and go. You walk around and
## listen. Nobody wears a name tag, and your handler doesn't know their faces either. When you think you know who
## someone is, stand next to them and mark them on your phone. Nobody tells you if you're right: you find out in the
## debrief, after you leave by the lift. Linger by a group and they notice you: some ask who you are (answer with your
## cover pieces), some just glance and carry on. Each person remembers how that went.
const Cover = preload("res://missions/gala/cover.gd")
const Talk = preload("res://missions/gala/talk.gd")   # what people think of you, as numbers
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/*.json
const SPEED := 3.6
const CAM_OFF := Vector3(0, 15.0, 9.5)
const ROOM := Vector2(20, 14)
const READ := 1.6                # right beside them
const HEAR := 3.2                # this close you can make out the words: everyone in the group you're standing with (Korean only, never English)
const NOTICE := 2.5              # stand this close to a group for a moment and they notice you
const LINGER := 1.0
const FAST := 20.0                # (tester) the clock runs this much faster, and lines take their length without playing
const COOL := 45.0
const HUNT := 2.8                 # security coming for you: brisk, but you can outwalk him
const OUT_AT := Vector3(-6.0, 0, 6.4)   # in front of the lift doors                # keep away from someone this long, nothing new odd, and their doubt cools a step
const TAG_RANGE := 2.6
const START := Vector3(-6.0, 0, 5.4)
const ELEVATOR := Vector3(-6.0, 0, 6.2)
const ROLES := ["host", "broker", "assistant", "security", "bartender"]
const ROLE_NAME := {"host": ["Host", "김 대표님"], "broker": ["Broker", "최 사장님"], "assistant": ["Assistant", "윤 비서"],
	"security": ["Head of security", "팀장님"], "bartender": ["Bartender", "바텐더"]}
const FEMALE := ["assistant", "bartender", "g1", "g4", "g6"]
const TALKERS := ["host", "broker", "assistant", "g1", "g2", "g3", "g4", "g5", "g6"]
static var LINES: Dictionary = Lines.data("gala").lines
static var GLOSS: Dictionary = Lines.data("gala").gloss   # the hard words come translated, so you can work out the rest (fewer each mission)
var no_clues := false             # (tester) nobody sees, tells, or talks shop: other tests stay predictable
const NEWS_SEE := 8.0              # this close to something happening, a guest sees it
const NEWS_WHO := {"eric2": ["host", "assistant"]}   # who passes it on to whom (everything else: anyone at the party but Choi)
static var BACK: Dictionary = Lines.data("gala").back   # your turn: what you can ask (you've heard each of these asked of you)
const HUH := ["x_again", "x_huh1", "x_huh2", "x_huh3"]   # they didn't quite get you
static var ANS: Dictionary = Lines.data("gala").ans   # what each of them says when you ask (the broker gives little away)
static var EN_MORE: Dictionary = Lines.data("gala").en_more   # (English mode) what the lines with no English beside them mean
var english := false              # text in English (the voices stay Korean): for testing what things do
var en_btn: Button
var EN := {}
static var CHECK: Dictionary = Lines.data("gala").check   # "I heard you're…?": they check what someone told them
static var SMALL: Array = Lines.data("gala").small
static var HANDLER: Dictionary = Lines.data("gala").handler
const HEAT := [2, 4, 6]          # how much doubt in the room (everyone's added up) before: talk, security watches you, security comes
const ASKERS := ["host", "broker", "assistant", "g1", "g2", "g3", "g4", "g5", "g6"]   # who might ask who you are
const GUARDS := ["security", "guard"]   # they can too, and they doubt you like anyone; but they don't gossip, and don't go off with you
static var REACT: Dictionary = Lines.data("gala").react
const SPOTS := {   # where people gather
	"bar": Vector3(6.6, 0, -1.0), "buffet": Vector3(-4.0, 0, -1.6), "window_l": Vector3(-5.5, 0, -5.3), "window_r": Vector3(1.0, 0, -5.3),
	"balcony": Vector3(6.5, 0, -5.3), "lounge": Vector3(3.6, 0, 3.6), "middle": Vector3(-0.6, 0, 1.2), "door": Vector3(-8.3, 0, 2.5),
	"elevator": Vector3(-6.0, 0, 4.6),
}
const GUEST_SPOTS := ["bar", "buffet", "window_l", "window_r", "balcony", "lounge", "middle"]
var test := false
var people: Array = []          # {id, role, body, look, audio, ko, en, tag, spot, slot, timer, busy, leaving, gone}
var slots_taken := {}           # "spot:i" -> person id
var clock := 0.0
var talk_cd := 3.0
var talks := 0                  # conversations going right now
var talk_count := 0
var recent: Array = []          # kinds of conversation lately, so the same one doesn't come round again at once
var played: Array = []
var arrivals := [[35.0, "g5"], [70.0, "g6"]]
var leave_at := 0.0
var clips := {}
var player: CharacterBody3D
var body_mesh: Node3D
var phone_prop: MeshInstance3D
var cam: Camera3D
var hvoice: AudioStreamPlayer
var guesses := {}               # role -> the id of whoever you marked as that
var done := false
var linger_spot := ""            # the group you're standing by, and for how long
var linger_t := 0.0
var reacted := {}                # groups that already reacted to you this time you came over
var reactions: Array = []        # (tester) what groups did: ask, glance, ignore, cold
var asking := {}                 # whoever is waiting for your answer
var ask_fact := {}
var ask_q := 0
var ask_tries := 0
var ask_t := 0.0
var ask_phone := false           # you checked your phone while they waited
var ask_busy := false
var ask_group: Array = []
var ask_check := false           # they're checking something they heard about you
var ask_text := ""
var back := false                # your turn: you ask them
var convo := {}                  # the conversation you're in (talk.gd picks their moves): subject, asked_you, you_asked, missed, talks. Empty: none, or a set piece (the door, the assistant's check, the deal)
const SAY_UP := 4.0              # walk up to someone: "Say something?" stays up this long, then it's their move
const SAY_TEXT := "Say something?"
var say_t := 0.0
var say_for := {}                # who it's for
var skip_turn := false           # (tester) answers end without your turn
var hear_btn: Button
var talk_btn: Button
var comp_btn: Button
var done_btn: Button
var ask_clip := ""
var picked: Array = []
var me_voice: AudioStreamPlayer
var phone_open := false
var last_handler := ""
var lift_pad: MeshInstance3D     # the lit floor in front of the lift: stand on it to leave
var ring: MeshInstance3D          # under whoever your phone would point at
var hold := false
var playing := false            # (play mode) an outside player drives the party by text commands
var plog: FileAccess
var tile_map := {}
var hunting := false             # security is coming for you
var hunted := false
var heat_stage := 0               # 0 calm · 1 people talk · 2 security shadows you · 3 he comes for you
var no_heat := false              # (tester) doubt in the room doesn't bring security
var talk_wait := {}               # you tapped Talk while they were mid-chat: they turn to you when it's done
var hunt_wait := 0.0              # he checks in on his earpiece before he comes: your head start
const MAG := 8
var ammo := MAG                   # a silenced pistol: whoever you hit goes down
var gun_prop: MeshInstance3D
var shoot_btn: Button
var downed: Array = []            # who you took down
var glass := false                # a wine glass in your hand: throw it and everyone looks where it smashes
var glass_prop: MeshInstance3D
var throw_btn: Button
var noise_at := Vector3.ZERO      # where it smashed
var distract_t := 0.0             # security's gone to look at the mess this long
var distract_go := false          # (he's still walking over)
const BR := Vector3(-50.0, 0, 0)          # the back room: far off, so from the party you can't see in (nor the party from in there)
const DOOR_IN := Vector3(-9.3, 0, 2.5)    # in front of the brown door
const BR_ENTRY := Vector3(-46.6, 0, 0)    # just inside the back room's door
const BR_SEAT := Vector3(-51.5, 0, -1.5)  # where the broker waits for you
const REAL_WARN := 150.0           # the handler hears the real Eric Shin is downstairs
const REAL_AT := 210.0             # and he steps out of the lift
var real := {}                     # the real buyer
var real_stage := 0                # 0 not yet · 1 warned · 2 in the room · 3 he's told them
var no_real := false
var no_ask := false                # (tester) nobody walks up and asks you anything               # (tester) he doesn't come unless a test sends him
var blown := false
var blow_t := 0.0                  # word reaches the broker in the back room
var right_btn: Button
const SIPS := 10
var inv: Array = ["gun"]           # what you carry (the gun starts in the bag)
var hand := ""                     # what's in your hand: "" · drink · gun · drive
var sips := 0
var hand_btn: Button               # tap: the obvious thing · hold: a ring of options
var bag_btn: Button
var bag_box: HBoxContainer         # the bag open: your items, and Back
var bag_open := false
var ring_box: Control
var ring_open := false
var holding := false
var hold_t := 0.0
var placed: Array = []             # glasses you put down: {node, sips}
var offer_mode := false
var offer_kind := "give"           # give · spill: what tapping someone does
var real_out := false              # the real Eric Shin, out cold in a stall
var deal_now: Array = []           # tonight's deal: the broker's three questions and their answers
var guest_ans := {}               # each guest's answers tonight: {gid: {"name": [index, Korean, English], …}}
static var NAMES_F: Array = Lines.data("gala").names_f
static var NAMES_M: Array = Lines.data("gala").names_m
static var JOBS: Array = Lines.data("gala").jobs
static var FROM: Array = Lines.data("gala").from
static var HOSTS: Array = Lines.data("gala").hosts
var glass_full: StandardMaterial3D
var glass_empty: StandardMaterial3D
var offer_rings: Array = []        # [person, ring]
var tap_at := Vector2.ZERO
var tap_t := 0.0
var touch_pos := Vector2.ZERO      # where your finger is (or last was)
var gate := ""                    # who's taking you to the broker: "assistant" or "host"
var gate_by := {}
var gate_check := false           # the assistant is checking who you are
var door_open := false
var in_back := false
var deal_step := -1               # the broker's check: -1 not yet, then each question in turn
var deal_ask := false
var has_drive := false
var killed := false
var drive_prop: MeshInstance3D
var back_door: Node3D
var waiter: Node3D
var waiter_t := 0.0
var fade: ColorRect
var escorting := false           # caught: he walks you out                # (tester) everyone stays put
# screen
var goal: Label
var sub: Label
var sub_t := 0.0
var phone_btn: Button
var phone_ui: PanelContainer
var role_btns := {}
var leave_btn: Button
var ask_ui: PanelContainer
var ask_label: Label
var ans_label: Label
var tile_box: HBoxContainer
var say_btn: Button
var end_ui: PanelContainer
var end_text: Label
const RR := Vector3(-50.0, 0, 30.0)        # the restroom (far off, like the back room)
const ST := Vector3(-50.0, 0, -30.0)       # the staff corridor
const RR_DOOR := Vector3(8.6, 0, 4.6)      # in front of the restroom door (right wall)
const ST_DOOR := Vector3(-8.6, 0, -4.5)    # in front of the staff door (left wall: a card reader)
const BREAKS := [[60.0, 105.0], [150.0, 180.0]]   # when Choi steps into his room for a while
var in_rest := false
var door_lock := Vector3.INF       # where you came through: doors wait till you've walked away from it
var in_staff := false
var came_back_way := false         # you came into Choi's room through the staff corridor
var disguised := false             # in the guard's jacket and mask: nobody knows you
var no_breaks := false             # (tester) Choi keeps out of his room unless a test sends him
var force_pp := -1                 # (tester) 1 = the next pickpocket works, 0 = you're caught
var guard_t := 80.0                # when the guard next goes to the restroom
var my_mask: MeshInstance3D
var again_btn: Button
var menu_btn: Button               # Menu: stop, restart the mission, or go to the main menu
var hurt: ColorRect                # a red flash when you're hit
var drunk := 0                     # sips all night (you never sober up)
var armed := false                 # security's drawn his gun
var sec_fire_t := 0.0
var hits := 0                      # two and you're dead
var shot_dead := false
var force_hit := -1                # (tester) 1 = his next shots hit, 0 = they miss
var holster: MeshInstance3D        # security's gun: on his hip, then in his hand
var joy_draw: Control
var joy_center := Vector2.ZERO
var joy_vec := Vector2.ZERO
var joy_touch := -1
const PALETTE := [[Color(0.85, 0.85, 0.82), "pale grey"], [Color(0.12, 0.12, 0.14), "black"], [Color(0.2, 0.25, 0.4), "navy"],
	[Color(0.14, 0.15, 0.16), "charcoal"], [Color(0.95, 0.95, 0.95), "white"], [Color(0.7, 0.2, 0.3), "red"], [Color(0.3, 0.3, 0.5), "slate blue"],
	[Color(0.5, 0.4, 0.25), "brown"], [Color(0.6, 0.5, 0.7), "lavender"], [Color(0.25, 0.45, 0.4), "teal"], [Color(0.8, 0.6, 0.3), "amber"]]
var look_names := {}
const SURFACES := [   # where a glass can be put down: [centre, half size (x, z), top]
	[Vector3(8.2, 0, -1.0), Vector2(0.4, 2.1), 1.1], [Vector3(-4.0, 0, -1.6), Vector2(1.5, 0.5), 0.9], [Vector3(3.6, 0, 3.6), Vector2(0.5, 0.5), 0.4],
	[BR + Vector3(-1.5, 0, 0), Vector2(0.9, 0.5), 0.42], [BR + Vector3(3.2, 0, 0), Vector2(0.4, 1.0), 1.0]]
var _fails := 0
