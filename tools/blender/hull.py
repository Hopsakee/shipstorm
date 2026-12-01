"""Builds the model of the hull (looks only) and saves it as assets/hull.glb.

What it makes: a first-century Galilee fishing boat hull with real planks
(each plank's lower edge stands out over the one below), ribs that run up the
sides, a keel timber, a curved post at bow and stern, a rail on the edge, a
thick band under the top plank, a small deck at each end, and a slightly
larger dark copy turned inside out, which shows as a dark line around the hull.

Every size and colour is read from scripts/tuning.gd, so the model always has
the length, width, depth and edge height the physics uses, and the floor
inside lies exactly where the sailors stand. Nothing is typed in twice.

The model carries four named colour slots: wood, wood_light, wood_dark and
outline. Godot fills them with the colours from the tuning file; the colours
in the file itself are only for the preview pictures. A fifth part, sea_lid,
is an invisible lid over the open hull that keeps the sea from being drawn
inside the boat.

How to run (from the repository folder):
    blender -b --factory-startup --python tools/blender/hull.py
    blender -b --factory-startup --python tools/blender/hull.py -- --preview some/folder
The second form also renders preview pictures into that folder.

Directions are Godot's: x = to starboard, y = up, z = to the stern.
"""
import math
import os
import re
import sys

import bpy
from mathutils import Euler, Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


# --- Reading the tuning file --------------------------------------------------

def read_tuning():
    """Every simple constant from scripts/tuning.gd: numbers, Vector2/3 and Color."""
    kinds = {"Vector2": lambda *a: tuple(a), "Vector3": lambda *a: tuple(a), "Color": lambda *a: tuple(a)}
    values = {}
    pattern = re.compile(r"^const\s+(\w+)\s*(?::\s*\w+\s*)?:?=\s*([^#]+?)\s*(#.*)?$")
    with open(os.path.join(REPO, "scripts", "tuning.gd"), encoding="utf-8") as file:
        for line in file:
            found = pattern.match(line)
            if not found:
                continue
            try:
                values[found.group(1)] = eval(found.group(2), {"__builtins__": {}}, kinds)
            except Exception:
                pass  # lists, texts and sums of other constants are not needed here
    return values


T = read_tuning()
LENGTH, BEAM, DEPTH = T["HULL_LENGTH"], T["HULL_BEAM"], T["HULL_DEPTH"]
SHEER, ROUNDNESS, SHELL = T["HULL_SHEER"], T["HULL_ROUNDNESS"], T["HULL_SHELL_THICKNESS"]
HALF, HALF_BEAM = LENGTH * 0.5, BEAM * 0.5
KEEL_Y = -T["HULL_COM_HEIGHT"]
TOP_Y = DEPTH - T["HULL_COM_HEIGHT"]
INNER_HALF_BEAM = HALF_BEAM - SHELL
INNER_HALF = HALF - SHELL
PROW = T["PROW_LENGTH"]
STRAKES = int(T["HULL_LOOK_STRAKES"])
LAP = T["HULL_LOOK_PLANK_LAP"]
OUTLINE = T["HULL_LOOK_OUTLINE"]
RAIL_W, RAIL_H = T["HULL_LOOK_RAIL_WIDTH"], T["HULL_LOOK_RAIL_HEIGHT"]
POST_W, POST_D = T["HULL_LOOK_POST_WIDTH"], T["HULL_LOOK_POST_DEPTH"]
KEEL_W, KEEL_D = T["HULL_LOOK_KEEL_WIDTH"], T["HULL_LOOK_KEEL_DEPTH"]


# --- The shape, the same as scripts/hull_shape.gd -----------------------------

def rim_y(z):
    """Height of the hull's edge at a place along the ship (the sheer); it keeps rising over the ends."""
    along = z / HALF
    return TOP_Y + SHEER * along * along


def resample(line, count):
    """count + 1 points spread evenly along a bent line of (x, y) points."""
    lengths = [0.0]
    for a, b in zip(line, line[1:]):
        lengths.append(lengths[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    points, at = [], 0
    for i in range(count + 1):
        want = lengths[-1] * i / count
        while at < len(line) - 2 and lengths[at + 1] < want:
            at += 1
        span = lengths[at + 1] - lengths[at]
        part = 0.0 if span <= 0.0 else (want - lengths[at]) / span
        points.append((line[at][0] + (line[at + 1][0] - line[at][0]) * part,
                       line[at][1] + (line[at + 1][1] - line[at][1]) * part))
    return points


def half_section(rim, half_beam, bottom_y, depth):
    """Starboard half of a cross-section, from the keel out and up to the edge:
    the rounded bowl of hull_shape.gd, then straight up to the edge."""
    line = []
    for i in range(201):
        x = half_beam * i / 200
        line.append((x, bottom_y + depth * (x / half_beam) ** ROUNDNESS))
    if rim > line[-1][1]:
        line.append((half_beam, rim))
    return line


def end_shape(t):
    """One of the curved ends, at t = 0 (where the straight hull stops) to 1 (the tip):
    (half width, height of the bottom on the centreline, height of the edge, z measured from the middle)."""
    width = HALF_BEAM * (1.0 - t * t) ** T["HULL_LOOK_END_FULLNESS"]
    z = HALF + PROW * t
    return max(width, POST_W * 0.5), KEEL_Y + T["HULL_LOOK_END_RISE"] * t * t, rim_y(z), z


def outer_half(z, count):
    """Starboard half of the outside of the hull at z, as count + 1 points from keel to edge."""
    if abs(z) <= HALF + 1e-9:
        return resample(half_section(rim_y(z), HALF_BEAM, KEEL_Y, DEPTH), count)
    width, bottom, rim, _ = end_shape((abs(z) - HALF) / PROW)
    base = half_section(rim_y(HALF), HALF_BEAM, KEEL_Y, DEPTH)
    stretch = (rim - bottom) / (rim_y(HALF) - KEEL_Y)
    # Towards the tip the bottom narrows faster than the edge, so the sides lean outward (flare).
    t = (abs(z) - HALF) / PROW
    full_height = rim_y(HALF) - KEEL_Y
    line = []
    for x, y in base:
        narrow = 1.0 - T["HULL_LOOK_END_FLARE"] * t * (1.0 - (y - KEEL_Y) / full_height)
        line.append((x * width / HALF_BEAM * narrow, bottom + (y - KEEL_Y) * stretch))
    return resample(line, count)


def inner_half(z, count):
    """Starboard half of the inside of the hull at z: the floor the sailors stand on, then the side.
    Along the straight part this is exactly the floor of hull_shape.gd."""
    if abs(z) <= HALF + 1e-9:
        return resample(half_section(rim_y(z), INNER_HALF_BEAM, KEEL_Y + SHELL, DEPTH - SHELL), count)
    t = (abs(z) - HALF) / PROW
    width, bottom, rim, _ = end_shape(t)
    floor = KEEL_Y + SHELL
    base = half_section(rim_y(HALF), INNER_HALF_BEAM, floor, DEPTH - SHELL)
    stretch = (rim - bottom - SHELL) / (rim_y(HALF) - floor)
    full_height = rim_y(HALF) - floor
    line = []
    for x, y in base:
        narrow = 1.0 - T["HULL_LOOK_END_FLARE"] * t * (1.0 - (y - floor) / full_height)
        line.append((x * max(0.0, width - SHELL) / INNER_HALF_BEAM * narrow, bottom + SHELL + (y - floor) * stretch))
    return resample(line, count)


def stations():
    """The places along the ship (z) where the model has a cross-section, bow tip to stern tip."""
    ends = int(T["HULL_LOOK_END_STATIONS"])
    middle = int(T["HULL_LOOK_STATIONS"])
    out = [-(HALF + PROW * k / ends) for k in range(ends, 0, -1)]
    out += [-HALF + LENGTH * k / middle for k in range(middle + 1)]
    out += [HALF + PROW * k / ends for k in range(1, ends + 1)]
    return out


# --- Collecting flat faces ----------------------------------------------------

class Faces:
    """A heap of flat faces, each with a colour slot. Every face is turned so
    that its front looks the way its 'hint' arrow points."""

    def __init__(self):
        self.faces = []

    def add(self, points, slot, hint):
        clean = []
        for point in points:
            if not clean or (point - clean[-1]).length > 1e-6:
                clean.append(point)
        if len(clean) > 1 and (clean[0] - clean[-1]).length <= 1e-6:
            clean.pop()
        if len(clean) < 3:
            return
        normal = Vector((0.0, 0.0, 0.0))
        for i in range(1, len(clean) - 1):
            normal += (clean[i] - clean[0]).cross(clean[i + 1] - clean[0])
        if normal.length < 1e-9:
            return
        if normal.dot(hint) < 0.0:
            clean.reverse()
        self.faces.append((clean, slot))

    def sweep(self, rings, slot, inside_out=False):
        """A beam: closed rings of points joined along their length, with a lid on both ends."""
        sign = -1.0 if inside_out else 1.0
        centres = [sum(ring, Vector((0.0, 0.0, 0.0))) / len(ring) for ring in rings]
        for k in range(len(rings) - 1):
            a, b = rings[k], rings[k + 1]
            middle = (centres[k] + centres[k + 1]) * 0.5
            for m in range(len(a)):
                n = (m + 1) % len(a)
                quad = [a[m], a[n], b[n], b[m]]
                centre = sum(quad, Vector((0.0, 0.0, 0.0))) / 4.0
                self.add(quad, slot, (centre - middle) * sign)
        self.add(list(rings[0]), slot, (centres[0] - centres[1]) * sign)
        self.add(list(rings[-1]), slot, (centres[-1] - centres[-2]) * sign)


def fatter(rings, by):
    """The same beam, thicker by 'by' on every side and longer by 'by' at both ends (for the outline)."""
    out = []
    centres = [sum(ring, Vector((0.0, 0.0, 0.0))) / len(ring) for ring in rings]
    for k, ring in enumerate(rings):
        grown = []
        for point in ring:
            away = point - centres[k]
            # A box corner moves 'by' along both of its sides, so further along the diagonal.
            grown.append(point + away.normalized() * by * math.sqrt(2.0) if away.length > 1e-9 else point)
        out.append(grown)
    for k, other in ((0, 1), (-1, -2)):
        along = centres[k] - centres[other]
        if along.length > 1e-9:
            out[k] = [point + along.normalized() * by for point in out[k]]
    return out


def V(x, y, z):
    return Vector((x, y, z))


def outward(a, b):
    """For two neighbouring points on the starboard half of a section: the arrow pointing out of the hull."""
    arrow = Vector((b[1] - a[1], -(b[0] - a[0])))
    return arrow.normalized() if arrow.length > 1e-9 else Vector((1.0, 0.0))


# --- Building the hull --------------------------------------------------------

def build():
    hull, line = Faces(), Faces()
    zs = stations()
    wood = ["wood", "wood_light"]

    def lap_at(z):
        """Planks lie flatter on each other towards the tips, where they all meet the post."""
        over = max(0.0, abs(z) - HALF) / PROW
        return LAP * (1.0 - 0.8 * over)

    def skin_hint(centre, z):
        """Roughly 'out of the hull' for a face of the outside skin."""
        beyond = z - max(-HALF, min(HALF, z))
        return V(centre.x, centre.y - (KEEL_Y + rim_y(z)) * 0.5, beyond * 2.0)

    # The outside skin: planks from the keel up. The lower edge of each plank stands
    # out over the plank below it, and the little step under it is dark, like a seam.
    outside = [outer_half(z, STRAKES) for z in zs]
    for j in range(len(zs) - 1):
        for side in (-1.0, 1.0):
            for i in range(STRAKES):
                corners = []
                for k in (j, j + 1):
                    low, high = outside[k][i], outside[k][i + 1]
                    push = outward(low, high) * (lap_at(zs[k]) if i > 0 else 0.0)
                    corners.append((V(side * low[0], low[1], zs[k]),
                                    V(side * (low[0] + push.x), low[1] + push.y, zs[k]),
                                    V(side * high[0], high[1], zs[k])))
                (base0, low0, high0), (base1, low1, high1) = corners
                centre = (low0 + high0 + low1 + high1) / 4.0
                hull.add([low0, low1, high1, high0], wood[i % 2], skin_hint(centre, (zs[j] + zs[j + 1]) * 0.5))
                hull.add([base0, base1, low1, low0], "wood_dark", base0 + base1 - high0 - high1)

    # The inside skin, from the front of one small deck to the front of the other.
    # It is finer than the outside (four pieces per plank) so the floor follows hull_shape.gd closely.
    deck_z = HALF + PROW * T["HULL_LOOK_DECK_START"]
    inner_zs = sorted([z for z in zs if abs(z) < deck_z - 1e-6] + [-deck_z, deck_z])
    per_plank = 4
    fine = STRAKES * per_plank
    inside = [inner_half(z, fine) for z in inner_zs]
    for j in range(len(inner_zs) - 1):
        for side in (-1.0, 1.0):
            for i in range(fine):
                quad = [V(side * inside[j][i][0], inside[j][i][1], inner_zs[j]),
                        V(side * inside[j + 1][i][0], inside[j + 1][i][1], inner_zs[j + 1]),
                        V(side * inside[j + 1][i + 1][0], inside[j + 1][i + 1][1], inner_zs[j + 1]),
                        V(side * inside[j][i + 1][0], inside[j][i + 1][1], inner_zs[j])]
                centre = sum(quad, V(0, 0, 0)) / 4.0
                hull.add(quad, wood[(i // per_plank) % 2], V(-centre.x, rim_y(deck_z) + 0.5 - centre.y, 0.0))

    # An invisible lid over the open hull, at the height of the edge amidships and
    # exactly as wide as the inside there. Godot uses it to keep the sea from being
    # drawn inside the boat. It reaches as far as the inside planking does.
    def width_at(half, height):
        for a, b in zip(half, half[1:]):
            if b[1] >= height > a[1]:
                return a[0] + (b[0] - a[0]) * (height - a[1]) / (b[1] - a[1])
        return half[-1][0]
    lid = Faces()
    for j in range(len(inner_zs) - 1):
        w0, w1 = width_at(inside[j], TOP_Y), width_at(inside[j + 1], TOP_Y)
        lid.add([V(-w0, TOP_Y, inner_zs[j]), V(w0, TOP_Y, inner_zs[j]),
                 V(w1, TOP_Y, inner_zs[j + 1]), V(-w1, TOP_Y, inner_zs[j + 1])], "sea_lid", V(0, 1, 0))

    # The rail lying on the edge, on both sides, running round to the posts.
    reach = (RAIL_W - SHELL) * 0.5
    rail_rings = {-1.0: [], 1.0: []}
    for k, z in enumerate(zs):
        edge = outside[k][-1]
        for side in (-1.0, 1.0):
            out_x, in_x = edge[0] + reach, max(0.0, edge[0] - SHELL - reach)
            low, high = edge[1] - RAIL_H * 0.35, edge[1] + RAIL_H * 0.65
            rail_rings[side].append([V(side * in_x, low, z), V(side * out_x, low, z),
                                     V(side * out_x, high, z), V(side * in_x, high, z)])
    for side in (-1.0, 1.0):
        hull.sweep(rail_rings[side], "wood_dark")
        line.sweep(fatter(rail_rings[side], OUTLINE), "outline", inside_out=True)

    # The wale: a thick band along the lower edge of the top plank.
    stand_out, tall = T["HULL_LOOK_WALE_SIZE"]
    for side in (-1.0, 1.0):
        rings = []
        for k, z in enumerate(zs):
            low, high = outside[k][STRAKES - 1], outside[k][STRAKES]
            out = outward(low, high)
            up = Vector((-out.y, out.x))
            ring = []
            for a, b in ((0.0, -0.5), (1.0, -0.5), (1.0, 0.5), (0.0, 0.5)):
                spot = Vector(low) + out * (stand_out * a) + up * (tall * b)
                ring.append(V(side * spot.x, spot.y, z))
            rings.append(ring)
        hull.sweep(rings, "wood_dark")

    # The ribs: square timbers across the floor and up both sides to just under the rail.
    rib_w, rib_t = T["HULL_LOOK_RIB_WIDTH"], T["HULL_LOOK_RIB_THICKNESS"]
    z = -INNER_HALF + T["RIB_SPACING"] * 0.5
    while z < INNER_HALF:
        half = inner_half(z, fine)
        half[-1] = (half[-1][0], half[-1][1] - RAIL_H * 0.35)
        path = [(-x, y) for x, y in reversed(half)] + half[1:]
        rings = []
        for i, point in enumerate(path):
            before, after = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
            inward = Vector((-(after[1] - before[1]), after[0] - before[0])).normalized()
            top = Vector(point) + inward * rib_t
            rings.append([V(point[0], point[1], z - rib_w * 0.5), V(point[0], point[1], z + rib_w * 0.5),
                          V(top.x, top.y, z + rib_w * 0.5), V(top.x, top.y, z - rib_w * 0.5)])
        hull.sweep(rings, "wood_dark")
        z += T["RIB_SPACING"]

    # The keel timber under the bottom, from tip to tip.
    keel_rings = []
    for k, z in enumerate(zs):
        bottom = outside[k][0][1]
        keel_rings.append([V(-KEEL_W * 0.5, bottom - KEEL_D, z), V(KEEL_W * 0.5, bottom - KEEL_D, z),
                           V(KEEL_W * 0.5, bottom + KEEL_D * 0.3, z), V(-KEEL_W * 0.5, bottom + KEEL_D * 0.3, z)])
    hull.sweep(keel_rings, "wood_dark")
    line.sweep(fatter(keel_rings, OUTLINE), "outline", inside_out=True)

    # A post at bow and stern: it comes up out of the keel, stands above the edge
    # and leans a little outward at the top, where it is also a little thinner.
    for end in (-1.0, 1.0):
        _, bottom, rim, tip = end_shape(1.0)
        top = rim + T["STEM_POST_HEIGHT"]
        lean = T["HULL_LOOK_POST_LEAN"]
        rings = []
        for height, shift, thin in ((bottom - KEEL_D, 0.0, 1.0), (rim, 0.0, 1.0),
                                    ((rim + top) * 0.5, lean * 0.3, 0.9), (top, lean, 0.7)):
            back, front = tip - POST_D * 0.6 * thin + shift, tip + POST_D * 0.4 * thin + shift
            wide = POST_W * 0.5 * thin
            rings.append([V(-wide, height, end * back), V(wide, height, end * back),
                          V(wide, height, end * front), V(-wide, height, end * front)])
        hull.sweep(rings, "wood_dark")
        line.sweep(fatter(rings, OUTLINE), "outline", inside_out=True)

    # A small deck over the tip of each end, a wall under its front edge, and a beam along that edge.
    drop, beam = T["HULL_LOOK_DECK_DROP"], T["HULL_LOOK_DECK_BEAM"]
    wall = inner_half(deck_z, fine)
    deck_wide = wall[-1][0]
    for end in (-1.0, 1.0):
        edge = [(deck_z, deck_wide)]
        for k, z in enumerate(zs):
            if end * z > deck_z + 1e-6:
                edge.append((abs(z), max(0.0, outside[k][-1][0] - SHELL)))
        edge.sort()
        for (z0, w0), (z1, w1) in zip(edge, edge[1:]):
            y0, y1 = rim_y(z0) - drop, rim_y(z1) - drop
            for part, slot in (((-1.0, -1.0 / 3.0), "wood_light"), ((-1.0 / 3.0, 1.0 / 3.0), "wood"),
                               ((1.0 / 3.0, 1.0), "wood_light")):
                hull.add([V(w0 * part[0], y0, end * z0), V(w0 * part[1], y0, end * z0),
                          V(w1 * part[1], y1, end * z1), V(w1 * part[0], y1, end * z1)], slot, V(0, 1, 0))
        deck_y = rim_y(deck_z) - drop
        for side in (-1.0, 1.0):
            for i, (a, b) in enumerate(zip(wall, wall[1:])):
                if b[0] - a[0] > 1e-6 and a[1] < deck_y:
                    hull.add([V(side * a[0], a[1], end * deck_z), V(side * b[0], min(b[1], deck_y), end * deck_z),
                              V(side * b[0], deck_y, end * deck_z), V(side * a[0], deck_y, end * deck_z)],
                             wood[(i // per_plank) % 2], V(0, 0, -end))
        hull.sweep([[V(x, deck_y - beam * 0.7, end * (deck_z - beam * 0.5)),
                     V(x, deck_y + beam * 0.3, end * (deck_z - beam * 0.5)),
                     V(x, deck_y + beam * 0.3, end * (deck_z + beam * 0.5)),
                     V(x, deck_y - beam * 0.7, end * (deck_z + beam * 0.5))]
                    for x in (-deck_wide, deck_wide)], "wood_dark")

    # The dark line around the hull: the outside skin once more, pushed out a
    # little everywhere and turned inside out, so only its rim shows past the hull.
    ring_points = []
    for k, z in enumerate(zs):
        half = outside[k]
        ring_points.append([V(-x, y, z) for x, y in reversed(half)] + [V(x, y, z) for x, y in half[1:]])
    across = len(ring_points[0])
    pushes = [[V(0, 0, 0) for _ in range(across)] for _ in zs]
    for j in range(len(zs) - 1):
        for m in range(across - 1):
            corners = [(j, m), (j + 1, m), (j + 1, m + 1), (j, m + 1)]
            quad = [ring_points[a][b] for a, b in corners]
            normal = (quad[1] - quad[0]).cross(quad[2] - quad[0]) + (quad[2] - quad[0]).cross(quad[3] - quad[0])
            centre = sum(quad, V(0, 0, 0)) / 4.0
            if normal.dot(skin_hint(centre, centre.z)) < 0.0:
                normal = -normal
            for a, b in corners:
                pushes[a][b] += normal
    grown = [[ring_points[j][m] + pushes[j][m].normalized() * OUTLINE for m in range(across)]
             for j in range(len(zs))]
    for j in range(len(zs) - 1):
        for m in range(across - 1):
            quad = [grown[j][m], grown[j + 1][m], grown[j + 1][m + 1], grown[j][m + 1]]
            centre = sum(quad, V(0, 0, 0)) / 4.0
            line.add(quad, "outline", -skin_hint(centre, centre.z))
    return hull, line, lid


# --- Into Blender, and out as a file ------------------------------------------

def to_linear(value):
    """Godot's colours are screen colours; Blender wants them as amounts of light."""
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def make_material(name, colour, one_sided=False, flat=False):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = one_sided
    rgba = [to_linear(c) for c in colour[:3]] + [1.0]
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = rgba
    shader.inputs["Roughness"].default_value = 0.9
    if flat:
        shader.inputs["Emission Color"].default_value = rgba
        shader.inputs["Emission Strength"].default_value = 1.0
    material.diffuse_color = rgba
    return material


def make_object(name, faces, materials):
    """One object from a heap of faces. Blender has z up and y forward, so the points are turned over."""
    slots = list(materials.keys())
    points, shapes, slot_of = [], [], []
    for corners, slot in faces.faces:
        shapes.append(list(range(len(points), len(points) + len(corners))))
        points += [(p.x, -p.z, p.y) for p in corners]
        slot_of.append(slots.index(slot))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], shapes)
    for slot in slots:
        mesh.materials.append(materials[slot])
    mesh.polygons.foreach_set("material_index", slot_of)
    mesh.update()
    made = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(made)
    return made


def godot_to_blender(point):
    return Vector((point[0], -point[2], point[1]))


def render_previews(folder):
    """Pictures of the model alone: from the game's own camera, from the side, and into the bow."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = [to_linear(c) for c in T["SEA_STORM_CREST_COLOR"][:3]] + [1.0]
    background.inputs["Strength"].default_value = 1.5
    scene.world = world
    # The sun stands where the game's sun stands.
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("sun", sun_data)
    scene.collection.objects.link(sun)
    turn = T["SUN_ROTATION_DEGREES"]
    shining = Euler((math.radians(turn[0]), math.radians(turn[1]), 0.0), "YXZ").to_matrix() @ Vector((0, 0, -1))
    sun.rotation_euler = godot_to_blender(shining).to_track_quat("-Z", "Y").to_euler()
    # A weaker second light from the other side without shadows, so the shaded side can be judged too.
    fill_data = bpy.data.lights.new("fill", "SUN")
    fill_data.energy = 1.5
    fill_data.use_shadow = False
    fill = bpy.data.objects.new("fill", fill_data)
    scene.collection.objects.link(fill)
    fill.rotation_euler = godot_to_blender((-shining.x, shining.y * 0.6, -shining.z)).to_track_quat("-Z", "Y").to_euler()
    camera_data = bpy.data.cameras.new("camera")
    camera_data.sensor_fit = "VERTICAL"
    camera_data.angle_y = math.radians(T["CAMERA_FOV"])
    camera = bpy.data.objects.new("camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    views = {
        "hull_game_camera": (T["CAMERA_POSITION"], T["CAMERA_LOOK_AT"]),
        "hull_side": ((-9.0, 2.2, 3.5), (0.0, 0.5, 0.0)),
        "hull_bow_low": ((4.5, 1.2, -8.0), (0.0, 0.6, -1.0)),
        "hull_above": ((-3.0, 5.5, 5.5), (0.0, 0.3, 0.0)),
    }
    os.makedirs(folder, exist_ok=True)
    for name, (position, target) in views.items():
        camera.location = godot_to_blender(position)
        looking = godot_to_blender(target) - camera.location
        camera.rotation_euler = looking.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", scene.render.filepath)


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    hull, line, lid = build()
    materials = {
        "wood": make_material("wood", T["WOOD_COLOR"]),
        "wood_light": make_material("wood_light", T["WOOD_LIGHT_COLOR"]),
        "wood_dark": make_material("wood_dark", T["WOOD_DARK_COLOR"]),
    }
    outline = {"outline": make_material("outline", T["OUTLINE_COLOR"], one_sided=True, flat=True)}
    made = [make_object("Hull", hull, materials), make_object("HullOutline", line, outline),
            make_object("HullSeaLid", lid, {"sea_lid": make_material("sea_lid", (1.0, 1.0, 1.0))})]
    made[2].hide_render = True   # not in the preview pictures: in the game it is invisible too
    # The dark copy lies around the hull like a shell: it must not throw a shadow, or the hull is always in the dark.
    made[1].visible_shadow = False
    low = min(p.y for corners, _ in hull.faces for p in corners)
    high = max(p.y for corners, _ in hull.faces for p in corners)
    wide = max(abs(p.x) for corners, _ in hull.faces for p in corners)
    long = max(abs(p.z) for corners, _ in hull.faces for p in corners)
    print("HULL faces=%d outline_faces=%d half_width=%.3f half_length=%.3f lowest=%.3f highest=%.3f"
          % (len(hull.faces), len(line.faces), wide, long, low, high))
    for thing in bpy.data.objects:
        thing.select_set(thing in made)
    target = os.path.join(REPO, "assets", "hull.glb")
    os.makedirs(os.path.dirname(target), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=target, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True)
    print("SAVED", target, os.path.getsize(target), "bytes")
    if "--preview" in arguments:
        render_previews(arguments[arguments.index("--preview") + 1])


main()
