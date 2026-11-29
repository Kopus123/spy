# Spy box

A Korean-learning spy game, made in Godot 4.7. You go undercover at a Seoul penthouse party as Eric Shin, and you have to talk your way to the broker's drive in Korean.

- `spy/` is the Godot project (the car briefing, the party, the voices).
- `spy_src/gala/` holds the party's code in parts. `python tools/spy.py join` builds `spy/gala.gd` from them.
- `python tools/spy.py test` runs the party tests.
- `python tools/spy.py ship VERSION "message"` installs on the phone, then commits and pushes.

Split out of Kopus123/tal on 2026-11-28; the history before that is kept.
