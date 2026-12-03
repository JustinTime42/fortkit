"""Render the Bartizan tileset from its text sources (fortkit-pjsg, fortkit-cr49).

Run from this directory:  python3 -I render.py
Reads palette.txt and every other *.txt here. Writes atlas.png (1x), atlas-4x.png,
manifest.json (tile name -> atlas rectangle), citizens.png, fort.png, fort.gif.
Refuses a row of the wrong width, a tile of the wrong height, a colour not in the
palette, a duplicate name, or a transform of an unknown tile.
"""

import hashlib
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
SWAPPABLE = ("h", "c", "C")


def fail(msg):
    sys.exit(f"render: {msg}")


def load_palette(path):
    pal = {}
    for n, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        ch, col = line.split()
        if len(ch) != 1 or ch in pal:
            fail(f"{path.name}:{n}: bad or duplicate palette char {ch!r}")
        pal[ch] = None if col == "transparent" else tuple(int(col[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    return pal


def load_tiles(paths, pal):
    tiles, where = {}, {}

    def add(name, rows, loc):
        if name in tiles:
            fail(f"{loc}: duplicate tile {name} (first at {where[name]})")
        tiles[name], where[name] = rows, loc

    for path in paths:
        size, cur, rows, start = 16, None, [], None

        def close():
            if cur is not None:
                if len(rows) != size:
                    fail(f"{path.name}:{start}: tile {cur} has {len(rows)} rows, not {size}")
                add(cur, list(rows), f"{path.name}:{start}")

        for n, raw in enumerate(path.read_text().splitlines(), 1):
            line = raw.rstrip()
            if not line or line.startswith("#"):
                continue
            word = line.split()
            if word[0] in ("tile", "mirror", "rotate", "recolor", "size"):
                close()
                cur, rows = None, []
                if word[0] == "size":
                    size = int(word[1])
                elif word[0] == "tile":
                    cur, start = word[1], n
                else:
                    loc = f"{path.name}:{n}"
                    src = tiles.get(word[2])
                    if src is None:
                        fail(f"{loc}: {word[0]} of unknown tile {word[2]}")
                    if word[0] == "mirror":
                        add(word[1], [r[::-1] for r in src], loc)
                    elif word[0] == "rotate":
                        out = src
                        for _ in range(int(word[3]) // 90 % 4):
                            out = ["".join(out[len(out) - 1 - y][x] for y in range(len(out))) for x in range(len(out[0]))]
                        add(word[1], out, loc)
                    else:
                        table = dict(pair.split("=") for pair in word[3].split(","))
                        if any(v not in pal for v in table.values()):
                            fail(f"{loc}: recolor to a colour not in the palette")
                        add(word[1], ["".join(table.get(ch, ch) for ch in r) for r in src], loc)
                continue
            if cur is None:
                fail(f"{path.name}:{n}: pixel row outside a tile")
            if len(line) != size:
                fail(f"{path.name}:{n}: tile {cur} row is {len(line)} wide, not {size}")
            bad = set(line) - set(pal)
            if bad:
                fail(f"{path.name}:{n}: colour not in the palette: {sorted(bad)}")
            rows.append(line)
        close()
    return tiles


PAL = load_palette(HERE / "palette.txt")
SOURCES = sorted(p for p in HERE.glob("*.txt") if p.name != "palette.txt")
TILES = load_tiles(SOURCES, PAL)

# Citizen colours: deterministic from the actor id, as ambient life is.
HAIRS = ["#a0522d", "#d9a441", "#6b3b1f", "#c8c8c8", "#8c2f1a", "#2b2b2b", "#e0c070", "#7a4a8a"]
CLOTHS = [("#3d5a99", "#5578c0"), ("#8a3a3a", "#b05050"), ("#3e7a4a", "#58a066"), ("#7a5a2a", "#a07a3a"),
          ("#5a3d7a", "#7a58a0"), ("#2a6a6a", "#3e9090"), ("#9a6a1a", "#c89028"), ("#4a4a5a", "#6a6a80")]
# An apprentice wears the seat's colours, so a hand is known by its workshop.
SEAT_CLOTH = {"forge": ("#8a3a3a", "#b05050"), "warden": ("#2a6a6a", "#3e9090"),
              "mayor": ("#7a5a2a", "#a07a3a"), "workbench": ("#4a4a5a", "#6a6a80")}


def hexrgba(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def _dist(a, b):
    return sum((x - y) ** 2 for x, y in zip(a[:3], b[:3])) ** 0.5


def roster_swaps(roster):
    """Give each citizen of one fort a hair and clothing pair: deterministic from
    the actor id, never shared with another citizen of the same fort, and with
    the beard always distinct from the clothing (RGB distance above 110)."""
    used, out = set(), {}
    for actor in sorted(roster, key=lambda a: hashlib.sha256(a.encode()).hexdigest()):
        d = hashlib.sha256(actor.encode()).digest()
        start = d[0] * len(CLOTHS) + d[1]
        for step in range(len(HAIRS) * len(CLOTHS)):
            k = (start + step) % (len(HAIRS) * len(CLOTHS))
            hair, cloth = HAIRS[k // len(CLOTHS)], CLOTHS[k % len(CLOTHS)]
            if k in used or min(_dist(hexrgba(hair), hexrgba(c)) for c in cloth) <= 110:
                continue
            used.add(k)
            out[actor] = {"h": hexrgba(hair), "c": hexrgba(cloth[0]), "C": hexrgba(cloth[1])}
            break
    return out


FORT_ROSTER = ["emrith", "kethra", "ilva", "dunmar", "calder", "halric", "oswin"]
_SWAPS = roster_swaps(FORT_ROSTER)


def citizen_swap(actor):
    return _SWAPS[actor]


def seat_swap(seat):
    c, cl = SEAT_CLOTH.get(seat, CLOTHS[-1])
    return {"c": hexrgba(c), "C": hexrgba(cl)}


_cache = {}


def img(name, swap=None):
    key = (name, tuple(sorted((swap or {}).items())))
    if key not in _cache:
        rows = TILES[name]
        im = Image.new("RGBA", (len(rows[0]), len(rows)), (0, 0, 0, 0))
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                col = (swap or {}).get(ch, PAL[ch])
                if col:
                    im.putpixel((x, y), col)
        _cache[key] = im
    return _cache[key]


def write_atlas():
    names = list(TILES)
    cols = 16
    atlas = Image.new("RGBA", (cols * 16, -(-len(names) // cols) * 16), (0, 0, 0, 0))
    manifest = {}
    for i, name in enumerate(names):
        x, y = (i % cols) * 16, (i // cols) * 16
        atlas.paste(img(name), (x, y))
        w, h = img(name).size
        manifest[name] = {"x": x, "y": y, "w": w, "h": h}
    atlas.save(HERE / "atlas.png")
    atlas.resize((atlas.width * 4, atlas.height * 4), Image.NEAREST).save(HERE / "atlas-4x.png")
    (HERE / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    return len(names)


def write_citizens(roster):
    s = 4
    im = Image.new("RGBA", (len(roster) * 24 * s, 34 * s), (40, 40, 44, 255))
    draw = ImageDraw.Draw(im)
    font = ImageFont.load_default(size=14)
    swaps = roster_swaps(roster)
    for i, actor in enumerate(roster):
        sprite = img("dwarf_down_0", swaps[actor]).resize((64, 64), Image.NEAREST)
        im.alpha_composite(sprite, (i * 96 + 16, 8))
        draw.text((i * 96 + 48, 80), actor, fill=(232, 228, 216, 255), font=font, anchor="ma")
    im.save(HERE / "citizens.png")


# ---- the fort preview: a reduced map in the shape of bartizan-colony-layout.md ----
W, H = 40, 26
ROSTER = {"mayor": "emrith", "forge": "kethra", "warden": "ilva", "workbench": "dunmar"}


def fort_frame(t):
    ground = [["grass"] * W for _ in range(H)]
    for (x, y) in [(5, 9), (17, 10), (33, 9), (8, 18), (26, 19), (36, 15), (14, 15)]:
        ground[y][x] = "grass_flowers"
    over, labels = [], []

    def put(x, y, name, swap=None, dx=0, dy=0):
        over.append((x * 16 + dx, y * 16 + dy, name, swap))

    def room(x, y, w, h, name, floor="floor_wood", door=None):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                edge = yy in (y, y + h - 1) or xx in (x, x + w - 1)
                ground[yy][xx] = "wall" if edge else floor
        dx = door if door is not None else x + w // 2
        ground[y + h - 1][dx] = "door_open"
        labels.append((x, y, w, name))

    # perimeter wall with a gate
    for x in range(W):
        ground[0][x] = ground[H - 1][x] = "wall"
    for y in range(H):
        ground[y][0] = ground[y][W - 1] = "wall"
    ground[H - 1][20] = "door_open"
    # main road
    for x in range(1, W - 1):
        ground[10][x] = "path"
    for y in range(10, H - 1):
        ground[y][20] = "path"
    # river along the south
    for x in range(1, W - 1):
        ground[21][x] = "shore_n"
        ground[22][x] = ground[23][x] = "water" if (x + t) % 2 else "water_1"
    ground[21][20] = ground[22][20] = ground[23][20] = "path"  # the bridge, plainly

    fire = ["forge_fire", "forge_fire_1", "forge_fire_2"][t % 3]

    room(1, 1, 9, 7, "MAYOR'S OFFICE")
    put(2, 2, "bookshelf"); put(3, 2, "bookshelf")
    put(6, 4, "dwarf_sit", citizen_swap(ROSTER["mayor"]), dy=-9); put(6, 4, "desk")

    room(11, 1, 15, 8, "THE FORGE")
    put(12, 2, fire); put(14, 2, "anvil")
    put(24, 2, "banner")
    for i, who in enumerate(["kethra", "hand", "hand", None]):
        bx = 13 + i * 3
        if who == "kethra":
            put(bx, 5, "dwarf_sit", citizen_swap("kethra"), dy=-9)
        elif who == "hand":
            put(bx, 5, "hand_sit", seat_swap("forge"), dy=-9)
        put(bx, 5, "bench_lit" if who else "bench")
        if who:
            put(bx, 6, "crate"); put(bx, 6, ["glyph_task", "glyph_bug", "glyph_feature"][i], dx=4, dy=4)
    put(26, 8, ["post_green", "post_green", "post"][t % 3])

    room(27, 1, 7, 7, "WARDEN'S TOWER")
    put(29, 4, "dwarf_sit", citizen_swap("ilva"), dy=-9); put(29, 4, "bench_lit")
    put(31, 2, "banner_escalate")

    room(34, 1, 5, 7, "THE KEEP", floor="stone_floor", door=36)
    put(36, 2, "throne"); put(35, 4, "petitioner"); put(37, 4, "petitioner")

    # the job board and the gate's crates, in the open
    put(2, 11, "notice_board")
    for i, k in enumerate(["notice", "notice", "notice_chained"]):
        put(2, 11, k, dx=-4 + i * 4, dy=-1)
    put(5, 12, "crate"); put(5, 12, "glyph_unknown", dx=4, dy=4)
    labels.append((1, 10, 6, "JOB BOARD"))

    room(9, 12, 6, 5, "DEPOT", floor="stone_floor")
    put(11, 13, "cart_loaded")

    room(21, 12, 8, 6, "THE DUNGEON", floor="stone_floor", door=24)
    for i in range(2):
        put(22 + i * 2, 13, ["goblin_0", "goblin_1"][(t + i) % 2])
    for x in range(22, 28):
        put(x, 13, "cell_bars")

    room(30, 12, 9, 6, "THE ARCHIVE")
    for x in range(31, 38):
        put(x, 13, "bookshelf" if x % 3 else "bookshelf_empty")

    room(1, 14, 7, 6, "THE TAVERN")
    put(2, 15, "barrel"); put(4, 16, "tavern_table")
    put(3, 16, "dwarf_right_0", citizen_swap("dunmar"))

    # homes: the Chronicler asleep, the working citizens' beds empty
    room(9, 18, 11, 3, "HOMES", door=13)
    for i, actor in enumerate(["emrith", "kethra", "ilva", "dunmar", "oswin"]):
        put(10 + i * 2, 19, "bed_occupied" if actor == "oswin" else "bed", citizen_swap(actor))
    put(18, 18, "zzz", None)

    room(31, 18, 7, 3, "REGENT", floor="stone_floor", door=34)
    put(32, 19, "throne", dy=-4); put(32, 19, "dwarf_sit", citizen_swap("calder"), dy=-7)

    # a walker on the road, a dog on the wall, fishing at the river
    wx = 12 + t
    put(wx, 10, ["hand_right_0", "hand_right_1"][t % 2], seat_swap("forge"))
    put(30 + (t % 4), 24, ["dog_0", "dog_1"][t % 2])
    put(28, 20, "fishing_rod"); put(27, 20, "dwarf_right_0", citizen_swap("halric"))
    return ground, over, labels


def render_fort(t, s=2):
    ground, over, labels = fort_frame(t)
    im = Image.new("RGBA", (W * 16, H * 16))
    for y in range(H):
        for x in range(W):
            im.paste(img(ground[y][x]), (x * 16, y * 16))
    for px, py, name, swap in over:
        im.alpha_composite(img(name, swap), (px, py))
    big = im.resize((W * 16 * s, H * 16 * s), Image.NEAREST)
    draw = ImageDraw.Draw(big)
    font = ImageFont.load_default(size=11 * s // 2 + 4)
    for x, y, w, name in labels:
        cx, cy = (x + w / 2) * 16 * s, y * 16 * s + 3
        box = draw.textbbox((cx, cy), name, font=font, anchor="ma")
        draw.rectangle((box[0] - 3, box[1] - 2, box[2] + 3, box[3] + 2), fill=(94, 60, 34, 255), outline=(27, 27, 31, 255))
        draw.text((cx, cy), name, fill=(232, 228, 216, 255), font=font, anchor="ma")
    return big


if __name__ == "__main__":
    n = write_atlas()
    write_citizens(["emrith", "kethra", "ilva", "dunmar", "calder", "marrek", "veyra", "tova"])
    render_fort(0).save(HERE / "fort.png")
    frames = [render_fort(t).convert("P", palette=Image.ADAPTIVE) for t in range(6)]
    frames[0].save(HERE / "fort.gif", save_all=True, append_images=frames[1:], duration=350, loop=0)
    print(f"{n} tiles from {len(SOURCES)} source files; wrote atlas, manifest, citizens, fort.png, fort.gif")
