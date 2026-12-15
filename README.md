# Spy box (탈)

A spy game for learning Korean, made in Godot 4.7 for Android. You play an agent working undercover, and you get through each mission by understanding and speaking Korean. All dialogue is in Korean: tap any word for its meaning, and short English notes keep you oriented.

## Missions

### 1. The gala (갈라)
A penthouse party in Seoul. You pass as Eric Shin and have to get the broker's USB drive and get out.

What's in the game now:
- **The car briefing:** your handler gives you the deal facts (the item, the price, what you brought). The broker will test you on them.
- **The party:** guests, a bartender, the host and the broker's assistant. All talk is voiced Korean, with subtitles for anyone within earshot.
- **Conversations:** walk up to someone and "Say something?" shows for a few seconds: tap it to speak first, or it's their move. From then on they choose each move (ask you something, wait for you, or leave) from how keen they are, how much they like and trust you, and how suspicious they are (missions/gala/talk.gd; the numbers to tune are in talk.json).
  - What you say is judged on four checks: could they tell what you meant, does it fit your cover, order and endings, polite enough. Shaky Korean they understand isn't suspicious; anything that clashes with your cover is.
  - They leave the way that fits: a goodbye, a nod, coldly, or someone calls them away. Walking off mid-talk is rude (they're less keen next time) and counts against you only if they already doubt you.
  - The two guards talk too. A guard who doubts you doesn't leave: he asks you more, comes over to check you, and tells the head of security. Once the head of security is sure about you, he comes for you himself.
- **Two ways in:**
  - **Talk your way in:** the assistant checks your name and fetches the broker (최 사장님), and the host vouches for you if she likes you.
  - **Sneak in:** two masked guards, one with the keycard. Pickpocket people, knock the guard out in the restroom and take his jacket and mask, then use the staff door to the back room.
- **The back room:** a rich lounge behind the brown door. Pass the broker's check and you get the drive. Fail it and you're shot. Leave by the lift.
- **Things you can do:** an inventory with one item in your hand. Tap for the obvious action, or hold for a ring of options. Order wine from the bartender, then sip it, put it down, drop it, throw it or offer it. There's also a pistol, for fun.
- **Listening pays off:** guests who see something mention it later, and staff only talk shop with each other.
- **Your phone:**
  - a log of the last 10 lines you heard;
  - a search page that breaks a word into its parts;
  - up to 10 starred words, quizzed in the debrief.
  - Using it is rude mid-conversation and looks odd walking past people.
- **The debrief** grades the mission.

### 2. Fortress (화성)
The King gives you the Hwaseong fortress at Suwon to build. It's in progress, and it's being built backwards from its final stage.

What's in the game now:
- **The King's council at 창덕궁:** the King, officials and generals give you the job. Requirements: a wall that loops all the way round, four gates (the north one the biggest), a market and floodgates. Budget: 870,000냥 and 1,500 sacks of rice.
- **The site:** the real terrain of the area at a quarter of real size. It has hills, a stream, mud, rock, pines and brush. You walk or ride a horse (말).
- **Preparing the ground:** paint jobs on the map, then order the workers in Korean: a verb, then an ending. -아라/-어라 is for workers; -세요 and -십시오 are too polite and confuse them. The jobs:
  - cut trees and brush (pines give timber, and burning gives none);
  - dig the trench (the earth is piled on mounds);
  - pack it with a 달구 in teams of four;
  - drain mud, or it floods and caves in.
- **Planning:** sketch walls with your finger, and drag points to change them. Each stretch has its own settings: height, thickness, stone, brick or both, brick pattern, parapet and gun-hole spacing. Place gates, watchtowers and floodgates; a part that isn't on a wall falls. The head stonemason (석수) reviews the plan and marks the trench along it.
- **Building:**
  - **Walls:** ox carts bring stone from the quarry, workers carry it on their 지게, and the wall rises section by section with its earth bank (내탁) and merlons.
  - **Gates:** a stone base with an arched passage (홍예), then a timber pavilion (문루) and doors. 장안문 and 팔달문 get two storeys and an urn wall (옹성).
  - **Weak ground:** anything built on unpacked ground cracks or collapses.
- **Help when you skip the Korean:** a next-step line, a work list with progress bars, English notes for everything that happens, and a log of recent notes (기록). Progress saves automatically.

### Endings (어미)
Minigames for practising Korean verb endings, kept separate from the missions:
- **Intercept:** pin someone's texts in order.
- **Fix the slip (실수 고치기):** catch the wrong ending in your cover story.
- **Build it (조립):** a cipher machine that builds a word from its stem, middle and ending.
- **One night (하룻밤):** a CCTV night where the right reply differs only in its ending.

A mistake log brings back the endings you get wrong.

## Planned features

### The spy game
- **More missions:** some where you're not a spy, and a mask heist. In the heist you sneak into a masked party, work up to the leader's room and fight; each night is built from a few obstacles and guests.
- **Stealth and escapes:** getting caught starts an escape that tests your thumbs (tapping, aiming). Fights such as sword fights come later.
- **The gala:**
  - Marking people should matter.
  - Roles should show by more than where people stand.
  - Pickpocketing should take skill, not just tap and hope.
  - Being drunk means a chance to miss a throw or drop the glass, and throwing or spilling a drink makes the room suspicious.
  - Talk the real Eric away at the lift by posing as Choi.
  - Later waves: the real buyer arrives on a clock, and security gets a gun.
  - All the dialogue rewritten in one pass.
- **Talking:**
  - Interrupting a conversation looks rude.
  - Liars caught by how they say it.
  - Mishear a place or time and you end up there.
  - Formal vs casual speech opens doors or gives someone away.
  - Scenes you only hear: calls, voicemails, through a wall, the radio.
  - Cities with their own dialect (Seoul, Busan, Jeju).
  - A Korean internet on your phone: neighbourhood board, marketplace, news.
  - Korean notes, signs and diagrams in the world.
- **Stuck? Combine English words** (envelope + her) and your character does it the worst way that still works. It's funny, and it costs cover.
- **The world:** many places to go, some of them useless, so it feels real and nothing is labelled for you. More things to handle and investigate, not just conversations.
- **Learning:**
  - The English fades out over time, and later missions gloss less.
  - Weak words come back through new people and scenes, never as a review.
  - Phrases in your notebook.
  - Now and then a "what just happened?" with only a few guesses.
  - A better quiz for starred words.
  - An endings hub that teaches through sentences, not rules.
  - Fix the slip gets more than 8 lines.
  - A dial for how much the game makes you learn (retention, recognition…). The game estimates it from how you play and adapts the Korean, and you aim to keep it high without making it a chore.
  - Maybe a dictionary button on the menu.
- **Look and feel:**
  - Dark and cinematic, spy equipment, not minimal.
  - A main menu like a sword screen, but with a gun.
  - A phone screen like an audio log (waveform and transcript).
  - The camera zooms in on conversations.
  - Sound effects and a settings button.
  - Cutscenes with beautiful art.

### Fortress
- **Build the rest of the 48 components:**
  - watchtowers (next), then floodgates;
  - towers with windows, embrasures and pavilions on top;
  - the south secret tower;
  - a beacon tower with chimneys, sending signals with fire and smoke;
  - walkways, bridges, standalone wooden pavilions, flags and signs;
  - weapons.
- **More player settings:**
  - Watchtowers: frequency, height and size, material, number of windows, embrasures, pavilions on top.
  - Gates: size, shape, the shape of the wall around them, material, maybe the handle design.
  - Bridges: width, how they stay up (arches, triangles…), material, maybe embrasures. Where they go depends on the ground.
  - Pavilions: colour, size, design, masks on the sides, which component they sit on. Standalone pavilions need a purpose.
  - Floodgates: frequency, size, shape.
  - Beacon tower: whether to have one, how many chimneys, what each signal means. Bad signal choices confuse the army.
  - Weapons: where they go, and which type.
- **The town centre (market):** size, location, which activities it supports and what stands in it, made realistic after research.
- **Construction:**
  - cranes, pulleys and scaffolding for tall walls;
  - different kinds of workers (labourers, stonemasons, foremen);
  - paying workers with sacks of rice;
  - roads, kilns and sheds;
  - weather that changes day to day and affects the work.
- **Rules a real fortress has to follow:**
  - Arches keep doors and large windows standing; without them they collapse.
  - It has to be possible to build (no impossible shapes) and structurally sound.
  - It has to fit the budget, give the King what he asked for, and protect the people.
  - Missing a requirement fails in its own way: through war, failed construction, or the people and the King being unhappy.
- **Threats during construction:**
  - An ongoing war. Generals and officials predict where attacks will come, saying how sure they are: certain, pretty sure, unsure, or very unlikely.
  - Small attacks by foreign armies or bandits hit those places. The fortress needs to be at least partly built there to support the soldiers.
  - A lost attack costs money and destroys structures. Civilians die only if the enemy gets through quickly.
  - Attacks are watched from a 2D top view.
- **The stonemason as a guide on the site**, who has a life of his own and doesn't just stand there.
- **Korean:**
  - A learning system: hard words are glossed, easy ones aren't, and the help fades as you go.
  - The mission shouldn't be possible to finish without knowing some Korean.
- **A UI overhaul** as the mission grows.

## Where things are

Each mission and minigame keeps its scripts, scenes and data (its Korean lines and glosses, as .json) together in its own folder. New code goes in the folder of the thing it belongs to, never loose in `spy/`.

```
spy/                       the Godot project
  project.godot            settings; the game starts at gui/menu.tscn
  gui/                     shared screens: main menu, pause menu, the dialogue box (talk_box.gd)
  core/                    shared code: lines.gd (loads every data file; its WHERE list says where each one is),
                           agent_bridge.gd (the playtest remote control, only with --agent)
  missions/
    gala/                  mission 1: cover (the car briefing), gala (the party; built from spy_src/gala/),
                           gala_test (its tests), gala.json, cover.json, words.json
    fortress/              mission 2: court (the King's council) and the site, split into systems that each own
                           their part (its README is the map): hwaseong.gd sets them up, work_bar.gd, ground.gd, map_player.gd, stores.gd,
                           treasury.gd, notes.gd, order_talk.gd, groundworks.gd, crew.gd, planning.gd, planning_view.gd, planning_panel.gd, construction.gd, construction_meshes.gd; hwaseong_test.gd (its tests);
                           court.json, site.json, hwaseong.json (terrain)
  minigames/               the Endings games; progress.gd is the shared mistake log
    intercept/ slip/ parts/ night/ say/    each game's script, scene and data
  art/ fonts/ ui/ voice/   images, fonts, button images, recorded lines
spy_src/gala/              the party's code in numbered parts (edit these, not missions/gala/gala.gd)
tools/                     the helper scripts below
```

## Working on it

- `spy_src/gala/` holds the party's code in parts. `python tools/spy.py join` builds `spy/missions/gala/gala.gd` from them.
- `python tools/spy.py test NAME` runs a scene's tests, for example `hwaseong`, `court` or `menu`.
- `python tools/check_structure.py` checks the code's shape: shared code doesn't name a mission, missions don't name each other, and Fortress systems don't reach into the site or into each other. `spy.py test` runs it first.
- `python tools/spy.py bench` measures the Fortress site on the phone (ask first: it uses the phone, which must be unlocked): it opens the site on a copy of the save, runs a few situations (standing, no shadows, 75% resolution, the whole map, a wall going up, a big fire, a collapse) and prints frames a second, CPU and GPU time per frame, draw calls and triangles. The site's `bench.gd` does the measuring.
- `python tools/spy.py ship VERSION "message"` exports the APK, installs it on the phone, then commits and pushes. Versions go MAJOR.FEATURE.FIX.
- `python tools/subset_fonts.py` cuts the fonts down to the characters the game uses. The full fonts go in `fonts_full/`, which isn't in git.
- `python tools/hwaseong_terrain.py` builds `spy/missions/fortress/hwaseong.json` from elevation and map data.
- `python tools/play.py` plays the game from the command line, for playtesting agents. It only works when the game is started with `--agent`.

Split out of Kopus123/tal on 2026-11-28; the history before that is kept.
