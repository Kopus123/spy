# Fortress (화성): system map

Mission 2: build Hwaseong at Suwon (the user's design). Read this before changing anything here. Keep it current:
when a system moves or changes what it owns, update this map in the same commit.

## Scenes
- `court.tscn` / `court.gd`: the King's council (dialogue only), then off to the site. Ridden to again from the site (입궐) to plead for money.
- `hwaseong.tscn` / `hwaseong.gd`: the site. `hwaseong_test.tscn` is the same scene with the tests added (`hwaseong_test.gd`).

## The site's systems
Each system owns its state. Others ask it through its functions, or react to its signals; nobody else changes its
variables. A system asks only the layers below it, and announces upward with signals. The site (`hwaseong.gd`)
creates them in order, hands each what it needs, and connects the signals.

| Layer | System | File | Owns | Others use |
|---|---|---|---|---|
| scene | Site | `hwaseong.gd` | the wiring; the screen's buttons and labels; which way a touch goes; what a free worker does next (`_find_work`); the next-step line (it reads every system); the work list's rows gathered from the systems; the save file | |
| scene | Work bar | `work_bar.gd` | the work tools on the map, the cost line, the order button; painting and picking with a finger | `input`, `cost_text`, `put_down` |
| jobs | Planning | `planning.gd`, drawn by `planning_view.gd` (on the map: built grey, going up tan, damaged red), its settings panel `planning_panel.gd` (changes the plan only through `apply_set`, `deselect`, `toggle_scope`) | the walls and parts drawn (gates, towers and floodgates stand on the walls; the King's market stands on its own, inside the ring: `loose`, `inside_walls`), their settings and ids, costs, the stonemason's review, marking the trench; locks what's being built; undo | reads `walls`, `parts`; `seg_ends`, `on_wall`, `wall_dir_near`, `footprint`, `locked`, `redraw`; signal `changed` |
| jobs | Construction | `construction.gd`, drawn by `construction_meshes.gd` | picking what to build, building orders (each piece its own row in its order book; called off part way it's `stopped`, and ordered again it carries on for the rest of the cost), ox carts and piles, the building records (by plan id), cracking and collapse; damage from attacks (`damaged`, mended with a repair order, 고치다, paid by how bad; past `SEVERE` it falls; work under way is set back) | `state_of`, `standing`, `unfinished`, `left_of`, `damage`, `repair_cost`, `toggle_pick`, `order`, `cancel`, `assign`, `rows`; signals `ordered`, `picks_changed`, `changed` |
| jobs | Groundworks | `groundworks.gd` | marked and ordered cells (each with its order and its wages), its order book, packing teams and their 달구, earth thrown up by the trench, floods | `paint_at`, `mark_trench`, `order`, `cancel`, `take_task`, `busy`, `rows`; signals `work_ordered`, `marks_changed`, `changed` |
| services | Orders | `order_talk.gd` | calling an order out in Korean (verb, then ending), one flow for every job; the too-polite fine; the endings' English labels go after three right in a row (back after a wrong one) | `ask(job, frame, heard)`, `can_pay`, `wrong_word`; signal `given` |
| services | Crew | `crew.gd` | the workers and the foreman: figures, walking, hauling logs, going home; how many there are (killed in an attack: one at work finishes the load in hand first; hired back with 구하다, saved); who's hurt and for how long (laid up at the camp); the beds in the sheds (room to hire past eight; they rest at the nearest shed) | `send_to_patch`, `send_to_team` (`in_place`, `lift`, `release`), `carry`, `wake`, `fetch_logs`, `lose`, `hire`, `missing`, `able`, `hurt`, `heal`, `retire` |
| services | Injuries | `injuries.gd` | the user's design: workers hurt by falls working high, a trench flooding on them, wounds when the enemy gets inside, sickness on short rations or with no day off; light / bad / the worst (hired back); a doctor each time; the foreman says it; a day off (쉬다, ordered in Korean) rests them. Owns the days since the last day off | `fell` (Construction's `set_load`), `flooded` (Groundworks), `wounded` (War's `got_inside`), `rest_day`, `new_day`; signal `changed` |
| services | Roads | `roads.gd` | the user's design: roads drawn in 설계 (길 · road), picked with 쌓기 and ordered on their own with 닦다; built a section at a time from the mounds' earth (not through brush, over mud or across the stream); carts take the quickest way along built road, and the crew walks faster on it. Owns the roads, their picks, the cells under built road, how they're drawn | `add`, `delete_at`, `toggle_pick`, `hit_px`, `order`, `assign`, `has_work`, `rows`, `speed_at`, `route`; signals `changed`, `picks_changed` |
| services | Order book | `order_book.gd` | one system's orders under way: what, how many, how far; ticked done; saved by its owner (Groundworks and Construction each keep one) | `add`, `progress`, `shrink`, `drop`, `rows(cancel)` |
| services | Effects | `effects.gd` | what's seen only while it happens: fire and smoke where the crew burns, stones tumbling and dust when something falls (not saved) | `ignite`, `collapse` |
| services | Letters | `letters.gd`, checked by `letter_check.gd`, shown by `letter_view.gd` | the relay (the user's design): a worker tells you how the craft is done, in Korean, when a site event happens; you write it to Henry, your partner in America, in English; which lines were said and are waiting, his questions, the firm's money in America, the letters. `letter_check.gd` reads a letter for each line's facts (word families, negation, phrases in any order; right / wrong / missing / unclear, no AI) | `heard(event)` (wired to the jobs' `happened`), `send`, `answer`; signals `changed`, `post_came` |
| services | Plea | `plea.gd` (the plea itself at court: `court.gd`, `plea_view.gd`) | pleading to the King for more money: the site's clock, when you last pleaded, his anger, past pleas; `judge` (what he weighs: what you lack, waste, your sum and words, how often) and `amount` (a sum in Korean numbers or digits). The ride: `go()` puts what he weighs in the static `trip`, the court puts his verdict in `back`, the site `collect()`s it when it loads | `go`, `collect`, `judge`, `amount`, `english` |
| services | War | `war.gd`; each fight `battle.gd` (a plain step-by-step simulation, so watching and skipping give the same result), shown by `battle_view.gd` (it waits for 시작; after a break-in it rings where they got in and how) | the user's design: small attacks at random while you build (3–4 a build), a general's warning a month ahead (side and how sure; the less sure, the likelier it's wrong; now and then none), the big attack 1–2 years after 완공 (you can skip ahead), the outcome (defending is how the mission is won). Applies a fight's result: damage (Construction), dead workers (Crew), dead townspeople (Town), the King's reward and favour (Treasury, Plea) or what was carried off | `new_day`, `settle`, `declare_finished`, `skip_ahead`, `days_left`; signals `fight`, `happened`, `ended`, `changed` |
| services | Town | `town.gd` | how many live inside the walls (they settle with time, faster with the market, fewer as it fills toward a town's size (site.json war.settlers); more after a held attack) | `new_day`, `arrive`, `lose` |
| services | Calendar | `calendar.gd` | the site's clock and the date (from 28 Feb 1794, a day every 6 s, only while the workers are at work: planning and talking take no time; skipping ahead moves it on) | `tick`, `skip`, `days`, `text`; signal `day_passed` |
| services | King's orders | `kings_orders.gd` | the list behind 어명: the King's six orders from the council, each met only once it's built and standing (reads Planning and Construction; presenting the fortress to him isn't built yet) | `orders`, `all_met`, `toggle`; 완공 at the bottom (tap twice) tells War it's finished |
| services | Notes | `notes.gd` | the notes at the top, the 기록 log, the next-step line, the work list (rows kept and updated in place; a row's ✕, tapped twice, calls its order off) | `announce(text, warn, key)`, `set_next`, `set_rows` |
| owners of state | Treasury | `treasury.gd` | money and rice (part of every wage is paid in rice; the crew eats it while working; bought at a price; none left and the crew stops); the account the King asks about (spent, wasted, granted) | `can_afford`, `pay`; `Treasury.fmt(n)` |
| owners of state | Stores | `stores.gd` | timber and the yard, log piles, earth and its mounds | add, take, reserve, find |
| owners of state | Ground | `ground.gd` | the scale (`Ground.Q`: the land and everything on it at a quarter of real size), heights, what each cell is now, trees and brush (cut or burned), black burned ground, the stream, the land's mesh | `kind_of`, `height_at`, `has_plants`, `set_cell`, `remove_plant`, `burn_plant` |
| owners of state | Map and player | `map_player.gd` | the camera and the map, gestures, you and the horse | `gesture`, `pointer`, `ground_hit`, `m_per_px`; signals `map_toggled`, `zoomed`, `ride_changed` |

Shared: `../../gui/talk_box.gd` (the dialogue box; only the Fortress uses it so far; its `closed` signal lets a line wait its turn).

Site events: Groundworks and Construction announce `happened(event)` (cleared, burned, dug, packed, flooded, dammed, wall_built, gate_built, tower_built, floodgate_built, market_built, cracked, cracked_openings, fell, fell_loose, washed_out; `Letters.EVENTS`), from their order books' `finished` and from cracks and falls; War announces attack_held and attack_lost (and warned, final_held, final_lost, which no line uses). The site connects them to Letters.

## Saving
One file. Each system has `to_save()` (a dictionary of its own keys) and `from_save(sv)`; the site's `_saved()`
lists them in load order and refuses to save if two claim the same key. Old saves keep loading:
`test_saves/save_3_20.json` is a 3.20 save (building records still inside the plan, no ids), and the test checks
it loads with nothing lost, its records move to Construction, and the converted save round-trips unchanged.

## Data
`site.json`: every line the foreman, the stonemason and you say, the glosses, the costs, and the tuning numbers
(crew size, speeds, work times, how long unpacked walls take to crack and fall; `war`: when attacks come, how big, the soldiers, rewards, settlers, the hiring fee; the general's warning `warn_line` and the messenger's `held_line` and `finish_line` are the user's to write (doc tab "On the site"): empty, they show the bare facts in brackets; `done_lines`: the foreman's "it's done" lines, which slow the site tenfold while up). `court.json`: the council, and the King's budget (520,000냥, less than the whole fortress costs; the rest is pleaded for).
`hwaseong.json`: the terrain, made by `tools/hwaseong_terrain.py` from the repo root. `plea.json`: the King's lines at a plea and the words that count in yours, generated from the same doc. `letters.json`: the relay's lines, GENERATED from the user's doc "화성 · Lines to relay" by `lines_from_doc.py` (a tab per feature, Letters to Henry and Pleading to the King: ⋯ → Export → Markdown on each, then `python spy/missions/fortress/lines_from_doc.py`); never edit it by hand. The user writes the Korean and its meaning (never give them English sentences to translate); the facts and test letters under each line are ours, added once a line is written. Until then a line is a placeholder: said in brackets, in no letter. The tests use `test_saves/letters_example.json`, one worked line.

## Keeping the shape
`tools/check_structure.py` runs before every test (`python tools/spy.py test ...`). It fails the tests if a
system uses `site.`, calls another system's private function (`x._name`), or writes another system's variables;
only the site hands things over at setup, and the tests may look anywhere. It also checks the rules for all
missions (shared code doesn't name a mission; missions don't name each other).

## Tests
`python tools/spy.py test hwaseong` plays the whole site end to end (about 80 s): clearing, digging, packing, mud
and floods, planning, building walls, gates, towers and floodgates, cracking and collapse, the plan's locks and
undo, the letters (every test letter in the doc, then a whole relay), the war (a warning, an attack shown and skipped, the fight on made-up fields: a full ring holds, a gap or no walls doesn't; mending, hiring, 완공, skipping ahead, the big attack and the end), saving and the old-save check. The tests read and change state only through the `t_*` helpers at the top of
`hwaseong_test.gd`. `test court` plays the council. `python tools/spy.py bench` measures the site on the phone (`bench.gd`, on a copy of the save).
