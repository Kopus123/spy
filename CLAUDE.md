# CLAUDE.md

탈 (Spy box): a Korean-learning game in Godot 4.7 for Android. Missions are separate worlds
(gala, fortress, more to come); minigames practise verb endings. README.md has the folder map;
each mission folder has its own README (its systems) and may have its own CLAUDE.md (its rules).

## How to work here
Work as the project's software engineer, not just its coder: the user designs the game and
relies on you for every technical decision. Use engineering judgment to make the work as
efficient as possible, in effort, time and code, without ever cutting corners in the game
itself and without leaving problems that will cost more later (shortcuts that need undoing,
hidden coupling, fragile workarounds, things that only work until the game grows).

These rules are defaults with reasons. If one would make a change worse, don't follow it
blindly: do the better thing and say why.

A change is done when:
1. What was asked for works, fully, the way the real thing would.
2. Everything that worked before still works.
3. The next change is no harder to make than before.

Build what the game needs now, shaped so it can grow into a large game, but don't build
infrastructure for features nobody has asked for. Simple beats clever; modular doesn't mean
many tiny files.

## Before changing anything
- Find what already exists. If something similar is there (an inventory, the order flow, a
  dialogue box), reuse or extend it instead of writing a second one.
- Prefer what Godot already does (nodes, scenes, signals, resources, themes) over custom
  machinery. If a workaround seems needed, say why first; if it's temporary, write down its
  limits where the code is.
- Think through what the change touches and what could break before writing it.
- Size the change, and act accordingly:
  - small fix or tweak: do it, test it
  - normal feature: look at the systems it touches, then build it
  - a new shared system, or a change to how systems talk to each other: explain the plan
    (what owns what, who calls whom) before building
  - moving many files, large restructuring, deleting a feature: present the plan and wait
    for the user's go

## Where to look
- Working on a mission: its folder and the shared folders (core/, gui/, tools/). Look in
  other missions only when there's a reason (a shared change, tracing a dependency).
- Search for what you need and read around it; read further whenever that's needed to
  understand the code safely.

## How the code is organized
- Dependencies point one way: missions and minigames may use shared code; shared code never
  refers to a mission; missions never refer to each other; nothing circular. If shared code
  needs something mission-specific, the mission passes it in.
- Everything belonging to one mission or minigame (code, scenes, data, voices, art, its PC
  tools) lives in its folder. Something genuinely reused by more than one goes in a shared
  folder, once, instead of being copied.
- Each system owns its own state. Others ask it through a few named functions or react to its
  signals; they don't change its variables directly. Use a node, a resource or a plain class,
  whichever fits the job.
- Each fact has one source. A stone's price, weight and strength are defined once (in data)
  and everything else reads them. The same goes for code: one implementation of a thing, one
  source for a generated file, never hand-edit generated output.
- One job per file. Past ~500 lines, ask whether a file does more than one job; past ~800, it
  needs a reason. Split by job, never just to make it shorter.
- Prefer parts working together over long chains of scripts extending each other.
- Shared UI provides behaviour; each mission brings its own look (a theme).

## Changing code
- Keep changes minimal and coherent: rewriting one function cleanly is fine; rewriting a whole
  file to change part of it is not.
- Keep big refactors and features apart. A small refactor that makes the feature cleaner can go
  with it; say so.
- When something replaces old code, remove the old code.

## Runtime performance
- Update on events (signals), not by checking every frame. Per-frame work is only what really
  changes every frame (movement, animation).
- Keep work proportional to what changed, never to the size of the whole world: don't rebuild
  unchanged meshes, screens or resources.
- Measure before optimizing (timings, draw calls, triangles, on the phone when it's the phone
  that's slow). Never optimize by guessing.
- A clear drop in speed gets investigated before more is built on top of it.
- Speed never comes at the cost of how the game plays or looks.

## Bugs
- Find the root cause before fixing. Don't add a special case to hide a symptom, and never
  silence an error or loosen a test just to make it pass.
- If a bug can be reproduced, add a test that would have caught it.

## Testing
- `python tools/spy.py test NAME` plays a scene end to end. Test what changed and what depends
  on it; when shared code changes, test everything that uses it.
- Tests run before asking to install.

## Keep the work fast
- Don't redo what hasn't changed: no regenerating unchanged voices, fonts or files, no
  re-importing, no scanning or testing unrelated missions, no phone build when a local test
  answers the question.
- If a step keeps being slow, find out why instead of living with it.

## Installing and git
- Install only when the user says so: `python tools/spy.py ship X.Y.Z "message"`. Versions are
  MAJOR.FEATURE.FIX: a feature bumps FEATURE, a fix bumps FIX; an art-only build adds "a"
  after FEATURE (3.6a.0).
- If any check fails (tests, script errors on the phone), stop: no commit, no push.
- Commit before big moves; then work in small steps, testing and committing each.
- Commit messages carry no Claude co-author or attribution lines.

## The user and the game
- The user is a beginner at Korean. Any button with words they haven't been taught shows
  English too. Dialogue is Korean, every word tappable for its meaning. What people tell you
  (warnings, predictions, clues) stays in Korean: no English note that gives it away.
- No faces: people are faceless or masked.
- The missions are the user's designs: build what they ask and fill in details the way the
  real thing works; don't pitch features for their missions.
