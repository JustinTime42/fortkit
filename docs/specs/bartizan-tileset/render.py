import sys
from PIL import Image
def load(path):
    pal, tiles, cur, mode = {}, {}, None, None
    for n, raw in enumerate(open(path), 1):
        line = raw.rstrip("\n")
        if not line or line.startswith("#"): continue
        if line == "palette": mode = "pal"; continue
        if line == "end": mode = None; continue
        if mode == "pal":
            ch, col = line.split(); pal[ch] = None if col == "transparent" else tuple(int(col[i:i+2], 16) for i in (1, 3, 5)) + (255,); continue
        if line.startswith("tile "): cur = line[5:]; tiles[cur] = []; continue
        if len(line) != 16: sys.exit(f"{path}:{n}: tile {cur} row is {len(line)} wide, not 16")
        bad = set(line) - set(pal)
        if bad: sys.exit(f"{path}:{n}: unknown colour {sorted(bad)}")
        tiles[cur].append(line)
    for name, rows in tiles.items():
        if len(rows) != 16: sys.exit(f"tile {name} has {len(rows)} rows, not 16")
    return pal, tiles
def img(pal, rows):
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if pal[ch]: im.putpixel((x, y), pal[ch])
    return im
pal, tiles = load(sys.argv[1])
ims = {k: img(pal, v) for k, v in tiles.items()}
names = list(ims); cols = 8
atlas = Image.new("RGBA", (cols * 16, -(-len(names) // cols) * 16), (0, 0, 0, 0))
for i, k in enumerate(names): atlas.paste(ims[k], ((i % cols) * 16, (i // cols) * 16))
atlas.save("atlas.png")
# a small scene: the Forge, a home, the river, a jailed goblin
W, H = 14, 9
ground = [["grass"] * W for _ in range(H)]
for x in range(W): ground[8][x] = "water"
for x in range(W): ground[7][x] = "path"
for x in range(1, 9):
    ground[0][x] = "wall"; ground[5][x] = "wall"
for y in range(0, 6): ground[y][1] = "wall"; ground[y][8] = "wall"
for y in range(1, 5):
    for x in range(2, 8): ground[y][x] = "floor_wood"
ground[5][4] = "door"; ground[6][4] = "path"
things = {(3, 2): "forge_fire", (4, 2): "anvil", (6, 2): "bench_lit", (6, 3): "dwarf", (3, 4): "crate_bug",
          (10, 2): "bed", (11, 5): "goblin", (12, 5): "crate_bug"}
scene = Image.new("RGBA", (W * 16, H * 16))
for y in range(H):
    for x in range(W): scene.paste(ims[ground[y][x]], (x * 16, y * 16))
for (x, y), k in things.items(): scene.alpha_composite(ims[k], (x * 16, y * 16))
s = 4
scene.resize((W * 16 * s, H * 16 * s), Image.NEAREST).save("scene.png")
atlas.resize((atlas.width * s, atlas.height * s), Image.NEAREST).save("atlas-4x.png")
print(f"{len(names)} tiles; atlas {atlas.size}; scene {W}x{H} tiles at {s}x")
