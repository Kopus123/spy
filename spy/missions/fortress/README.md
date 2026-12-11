# Fortress (화성): system map

Mission 2: build Hwaseong at Suwon. Read this before changing anything here. Keep it current: when a system
moves or changes what it owns, update this map in the same commit.

## Scenes
- `court.tscn` / `court.gd`: the King's council (dialogue only), then off to the site.
- `hwaseong.tscn`: the site. `hwaseong_test.tscn` is the same scene with the tests added.

## The site today
The site is one object that every file reaches into; a refactor into separate systems is planned, one system
per step (below). Until it's done, this is where things are:

| File | What's in it |
|---|---|
| `map_player.gd` | **Map and player** (done): the camera (walking view and map, zoom, slide), the gestures (pinch, two-finger slide, drag to turn, tap to walk), you and the horse, and the land under a point on the screen. The site's tools get touches first and pass the rest on (`gesture`, `pointer`); it announces `map_toggled`, `zoomed`, `ride_changed` |
| `ground.gd` | **Ground** (done): the terrain (heights, what each cell is now), the land's mesh and colours, trees, bushes, rocks, the stream. Others ask `kind_of`, `height_at`, `has_plants`; change a cell with `set_cell(i, kind)` and cut with `remove_plant(i)` |
| `hwaseong.gd` | sets up the systems and connects them; keeps what only the whole site sees: the screen's buttons and labels, which way a touch goes, what a free worker does next (`_find_work`), the work list and the next-step line, and the save file: each system has `to_save()` (its own keys) and `from_save(sv)`, and `_saved()` lists them in load order |
| `work_bar.gd` | the work bar on the map: the tools, what's marked or picked and what it costs, the order button; painting and picking with a finger |
| `crew.gd` | **Crew** (done): the eight workers and the foreman, their figures and tools, walking, hauling logs to the yard, going home. Jobs hand work out through it: `send_to_patch`, `send_to_team` (`in_place`, `lift`, `release`), `carry` (a load from a pile to the work); `wake` when there's new work |
| `groundworks.gd` | **Groundworks** (done): marking cells on the map (`paint_at`, `mark_trench`), ordering them (`order`), the ordered cells, packing teams with their 달구, earth thrown up beside the trench, mud that floods. It hands the crew work (`take_task`, `finish`, `wants_hands`, `busy`) and announces `ordered`, `cell_done`, `work_ordered`, `marks_changed`, `changed`. Workers go through the Crew |
| `stores.gd` | **Stores** (done): timber and the yard, the log piles at the cuttings, earth and its mounds. Others ask it to add, take, reserve and find; where things go is decided by whoever asks. Known bug, left for a separate fix: the yard's logs never go down when timber is spent |
| `treasury.gd` | **Treasury** (done): money and rice. The only thing that changes them: others ask `can_afford(cost)` and `pay(cost)`; `Treasury.fmt(n)` writes an amount (870,000) |
| `order_talk.gd` | **Orders** (done): calling an order out to the foreman, one flow for every job: `ask(job, frame, heard)` runs the verb, then the ending, in the talk box. A too-polite ending is fined there and nothing happens; otherwise `heard(v, lines)` decides what the order does. `can_pay` and `wrong_word` give the foreman's answer and the note for running short of money and for a wrong verb |
| `notes.gd` | **Notes** (done): the notes at the top, the 기록 log, the next-step line and the work list. Everyone calls `notes.announce(text, warn, key)`; the site hands it the next-step text and the work list's rows |
| `hwaseong_test.gd` | extends hwaseong: the end-to-end test (`python tools/spy.py test hwaseong`) |
| `planning.gd` | **Planning** (done): walls, parts and their settings, costs, the stonemason's review, marking the trench. Walls and parts are the plan's own: others read them and ask `seg_ends`, `on_wall`, `wall_dir_near`, `footprint`… but don't change them. Every wall, stretch and part has a saved `id` (Construction's records go by it). What's being built or built is locked; undo changes the plan, never the building. Handed what it needs at setup; announces `changed` |
| `planning_view.gd` | the plan, drawn: the see-through model, stakes and string, the points, the King's gates' names, the sketch line |
| `construction.gd` | **Construction** (done): picking stretches and parts to build, what a building order does once it's understood, ox carts and the piles at the work, cracking and collapse. It keeps the building records (`state_of(stretch or part)`), by the plan's ids, and saves them (`built`); a save from before 3.21 had them inside the plan, and they're taken over on load. Workers carry for it through the Crew (`carry`); it announces `ordered`, `unit_done`, `picks_changed`, `changed` |
| `construction_meshes.gd` | what's built, drawn: walls, gates, towers, floodgates, in one mesh; reads Construction and the plan, changes nothing |
| `../../gui/talk_box.gd` | the dialogue box (only the Fortress uses it) |

Data: `site.json` (lines, glosses, costs, amounts), `court.json`, `hwaseong.json` (terrain, made by
`tools/hwaseong_terrain.py` from the repo root).

## The plan: systems and who owns what
Each system owns its data; it only asks the layers below it and announces upward (signals).

| Layer | System | Owns |
|---|---|---|
| scene | Site and Save | the wiring; saving and loading (asks each system for its part) |
| jobs | Planning | the walls and parts drawn, their settings, the review |
| jobs | Construction (+ structure meshes) | what's being built, progress, cracking and collapse |
| jobs | Groundworks | marked and ordered jobs, packing teams, floods |
| services | Orders | the Korean order flow (verb, then ending), one copy |
| services | Crew | the workers and their tasks |
| services | Notes | notes, log, work list, next-step line |
| owners of state | Treasury | money, rice |
| owners of state | Stores | timber and the yard, log piles, earth and mounds |
| owners of state | Ground | heights, cells, trees and brush, the stream |
| owners of state | Map and player | camera, map view, input, you and the horse |

Order of the steps (done: test helpers, Notes, Treasury, Stores, Ground, Map and player, Orders, Groundworks, Crew, Construction, Planning, Saving): test helpers, Notes, Treasury, Stores, Ground, Map and player, Orders, Groundworks,
Crew, Construction, Planning, Save; then this map is rewritten to match. Each step keeps old saves loading.
