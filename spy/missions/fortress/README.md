# Fortress (화성): system map

Mission 2: build Hwaseong at Suwon. Read this before changing anything here. Keep it current: when a system
moves or changes what it owns, update this map in the same commit.

## Scenes
- `court.tscn` / `court.gd`: the King's council (dialogue only), then off to the site.
- `hwaseong.tscn`: the site. `hwaseong_test.tscn` is the same scene with the tests added.
- `fortress.tscn` / `fortress.gd`: level 1, on hold. Nothing in the game opens it.

## The site today
The site is one object that every file reaches into; a refactor into separate systems is planned, one system
per step (below). Until it's done, this is where things are:

| File | What's in it |
|---|---|
| `site_land.gd` | every site variable (all 120), then the terrain, trees and stream |
| `hwaseong.gd` | extends site_land: you and the horse, camera and map, input, HUD and work bar, painting, the Korean order flow for clearing, the crew, logs and the yard, earth mounds, packing teams, mud and floods, notes, work list, next-step line, saving |
| `hwaseong_test.gd` | extends hwaseong: the end-to-end test (`python tools/spy.py test hwaseong`) |
| `site_plan.gd` | planning: walls, parts, settings, costs, the stonemason's review, marking the trench |
| `site_build.gd` | building: picking, its own copy of the order flow, ox carts, the crew's building jobs, cracking and collapse, the meshes for walls, gates, towers, floodgates |
| `../../gui/talk_box.gd` | the dialogue box (only the Fortress uses it) |

Data: `site.json` (lines, glosses, costs, amounts), `court.json`, `hwaseong.json` (terrain, made by
`tools/hwaseong_terrain.py` from the repo root), `fortress.json` (level 1).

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

Order of the steps: test helpers, Notes, Treasury, Stores, Ground, Map and player, Orders, Groundworks,
Crew, Construction, Planning, Save; then this map is rewritten to match. Each step keeps old saves loading.
