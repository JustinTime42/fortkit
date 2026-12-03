# Bartizan tileset: proof of method

Bead `fortkit-pjsg`. The Overseer, 2026-12-02: "I feel like we could make our own."

**The method.** Every tile is authored as text: a 16 x 16 grid, one character per pixel, colours from one shared palette (`tiles.txt`). A script (`render.py`, Python with Pillow) validates every row and colour, then renders the atlas and a preview scene. Run it as `python3 -I render.py tiles.txt` from this directory.

**Why text rather than generated images.**
- An agent can draw, edit and review a tile in a diff, the same way as code. The Warden can read a tile.
- One palette keeps every tile consistent; changing a colour recolours the set.
- No licence question, no external account, no outside tool. Everything is original and in the repo.
- Palette swaps per citizen (section 8 of `../bartizan-colony-layout.md`) are a lookup on the same text.

**What was proven, 2026-12-02.** 13 tiles (grass, path, water, wall, wood floor, door, anvil, forge fire, lit bench, bed, bug crate, dwarf, goblin) drawn by the Mayor in one pass and rendered to `scene.png` at 4x: a Forge room on a river. The renderer refuses a row that is not 16 wide or a colour not in the palette.

**What it does not prove.** Animation frames, the four-direction walk cycles, and whether hand-authored text scales to the full manifest (about 90 tiles and sprites). If drawing the sprites by text proves slow, an AI asset tool can draft a sprite that is then converted to this text form and reviewed. The text stays the source either way.

This directory is the proof only. The full set is the Bartizan fort's work.
