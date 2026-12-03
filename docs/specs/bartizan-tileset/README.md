# Bartizan tileset

Beads `fortkit-pjsg` (proof of method) and `fortkit-cr49` (the manifest). The Overseer, 2026-12-02: "let's do our tileset ourselves for now - it's easy to drop in replace with something else if the need arises". Staged here until the Bartizan fort is founded (`fortkit-up0r`); it moves into that repo then.

## The method

Every tile is text: one character per pixel, colours from one palette (`palette.txt`). Tiles are 16 x 16; item glyphs are 8 x 8 (`size 8`). Sources: `terrain.txt`, `furniture.txt`, `sprites.txt`, `glyphs.txt`, `effects.txt`. Besides `tile NAME` and its rows, a source may say:

- `mirror NEW SRC`: the left-right mirror (right-facing walk frames, the right end of a sign)
- `rotate NEW SRC DEGREES`: shore edges, the vertical fence
- `recolor NEW SRC x=y,...`: banner states, proving-post lamps, apprentices

`python3 -I render.py` (Pillow) checks every row, size, colour, name and transform, refusing the whole set on the first error, then writes:

- `atlas.png` and `manifest.json`: what the viewer loads (tile name to rectangle)
- `atlas-4x.png`: the atlas enlarged, for reading
- `citizens.png`: eight citizens from two forts, coloured by the per-fort rule below
- `fort.png` and `fort.gif`: a whole fort in the shape of `../bartizan-colony-layout.md`, still and animated (forge fire, water, a walking hand, goblins, the watchdog, the proving post)

## Citizens' colours

`h` (hair and beard) and `c`/`C` (clothing) are swapped per citizen. Within one fort every citizen gets a different hair and clothing pair, chosen deterministically from the actor id, and the beard is always distinct from the clothing. Apprentices (the fleet's extra hands) wear their seat's colours instead, so a hand is known by its workshop.

## Coverage of the manifest (layout spec section 8), 2026-12-02

96 tiles. Covered: terrain, furniture and fixtures, all seven item glyphs, citizens (four directions, two walk frames, sitting, asleep), apprentices, petitioner, goblin, watchdog, effects, world-map sites and terrain.

Changed from the manifest: the fort is drawn as DF draws it, top-down with interiors open, so roofs, windows and chimneys are dropped; wall corners and path corners are unnecessary at this scale.

Not yet drawn: walk frames for the petitioner and goblin, water corner pieces, skin-tone variety.
