## Outpost-42 city building blocks (docs/OUTPOST42.md). exec() it from a pass run in Blender:
##   exec(open(r"C:\Dev\hollowfront3d\tools\blender\o42_lib.py").read())
## - materials: our flat palette (the title screen exterior's, tools/blender/outpost42_build.py: pale hull plating,
##   gunmetal, bronze trim, cyan strips with magenta accents, warm windows) plus floors, glass, water, grass and the
##   Underdecks' grime;
## - Part: a flat-shaded mesh built from boxes / prisms / ring sectors / polygons, one material per shape;
## - pack(name): a POLYGON Sci-Fi Worlds model converted CLEAN, the way Outpost-42 wants it (unlike Ashfall's
##   scifi_worlds_lib.py, which recolours onto our dusty atlas and weathers): each face keeps the pack's own swatch
##   colour (sampled from its atlas into a per-face colour attribute "Col", so no pack texture enters the repo), and
##   the pack's emissive faces glow our cyan (cool) or amber (warm). pack(name, grime=True): the Underdecks' variant,
##   darkened and dirtied per face;
## - sign(): lit lettering on a plate (fonts converted to meshes: glTF has no text);
## - marker(): the named empties the game reads (District_, NPC_, Spawn_, Tram_Station_, Sit_, ...).
## The pack stays outside the repo (assets/packs/synty/scifi-worlds, git-ignored); the converted meshes live in the
## .blend.
import bpy, bmesh, math, os, random, colorsys
import numpy as np
from mathutils import Vector, Matrix

SFW = r"C:\Dev\hollowfront3d\assets\packs\synty\scifi-worlds\extracted\Assets\PolygonSciFiWorlds"
Z = Vector((0, 0, 1))
CYAN = (0.30, 0.85, 1.0)
AMBER = (1.0, 0.62, 0.22)
MAGENTA = (0.95, 0.30, 0.90)

# name: (base colour (sRGB-ish, linear-converted below), emission strength, alpha, roughness, metallic)
PALETTE = {
    "Hull": ((0.60, 0.62, 0.66), 0, 1, 0.55, 0.1),
    "HullWarm": ((0.66, 0.62, 0.56), 0, 1, 0.55, 0.1),
    "HullMid": ((0.33, 0.35, 0.39), 0, 1, 0.5, 0.2),
    "Shutter": ((0.40, 0.42, 0.45), 0, 1, 0.45, 0.55),          # (a closed front's rolled shutter: ribbed in the game, o42_shutter.gdshader)
    "HullDark": ((0.13, 0.145, 0.17), 0, 1, 0.45, 0.3),
    "Velvet": ((0.30, 0.10, 0.34), 0, 1, 0.85, 0.0),            # (Starlight Karaoke's walls: outpost42_qol.py)
    "Bronze": ((0.52, 0.34, 0.17), 0, 1, 0.35, 0.6),
    "Gold": ((0.78, 0.60, 0.28), 0, 1, 0.3, 0.8),
    "White": ((0.86, 0.87, 0.88), 0, 1, 0.5, 0.0),
    "Floor": ((0.72, 0.70, 0.66), 0, 1, 0.3, 0.0),          # polished stone-like plating
    "FloorDark": ((0.30, 0.31, 0.34), 0, 1, 0.35, 0.1),
    "FloorInlay": ((0.55, 0.40, 0.22), 0, 1, 0.3, 0.5),
    "Carpet": ((0.32, 0.12, 0.13), 0, 1, 0.9, 0.0),
    "CarpetBlue": ((0.10, 0.16, 0.30), 0, 1, 0.9, 0.0),
    "Wood": ((0.36, 0.22, 0.13), 0, 1, 0.6, 0.0),
    "Leather": ((0.28, 0.12, 0.08), 0, 1, 0.6, 0.0),
    "Grass": ((0.20, 0.42, 0.16), 0, 1, 0.9, 0.0),
    "Soil": ((0.24, 0.17, 0.11), 0, 1, 0.95, 0.0),
    "Water": ((0.06, 0.22, 0.30), 0.15, 0.85, 0.05, 0.0),
    "Glass": ((0.30, 0.45, 0.55), 0, 0.05, 0.15, 0.0),
    "GlassDome": ((0.25, 0.40, 0.50), 0, 0.03, 0.15, 0.0),
    "Hologram": ((0.30, 0.85, 1.0), 3.0, 0.45, 0.2, 0.0),
    "Strip_Cyan": (CYAN, 6.0, 1, 0.5, 0.0),
    "Strip_Amber": (AMBER, 6.0, 1, 0.5, 0.0),
    "Strip_Magenta": (MAGENTA, 5.0, 1, 0.5, 0.0),
    "Window_Warm": ((1.0, 0.70, 0.36), 4.0, 1, 0.5, 0.0),
    "Window_Cool": ((0.78, 0.90, 1.0), 3.0, 1, 0.5, 0.0),
    "Lamp": ((1.0, 0.86, 0.66), 8.0, 1, 0.5, 0.0),
    "Sign": (AMBER, 7.0, 1, 0.5, 0.0),
    "SignCyan": (CYAN, 7.0, 1, 0.5, 0.0),
    "Light_Red": ((1.0, 0.12, 0.08), 12.0, 1, 0.5, 0.0),
    "Light_Green": ((0.20, 1.0, 0.35), 12.0, 1, 0.5, 0.0),
    "Rail": ((0.18, 0.19, 0.22), 0, 1, 0.3, 0.7),
    "Target": ((0.80, 0.78, 0.70), 0, 1, 0.8, 0.0),
    "TargetRed": ((0.70, 0.12, 0.10), 0, 1, 0.8, 0.0),
    "Felt": ((0.08, 0.30, 0.18), 0, 1, 0.9, 0.0),
    "ChessLight": ((0.85, 0.82, 0.74), 0, 1, 0.4, 0.0),
    "ChessDark": ((0.12, 0.10, 0.09), 0, 1, 0.4, 0.0),
    "Cloth_Kessler": ((0.62, 0.48, 0.20), 0, 1, 0.8, 0.0),  # Kessler grey-and-amber banners
    "Cloth_Blue": ((0.12, 0.22, 0.42), 0, 1, 0.8, 0.0),
    "Cloth_Red": ((0.50, 0.10, 0.10), 0, 1, 0.8, 0.0),
    "MedWhite": ((0.90, 0.93, 0.92), 0, 1, 0.5, 0.0),
    "MedGreen": ((0.20, 0.62, 0.45), 0, 1, 0.5, 0.0),
    # the Underdecks: grimy, rusty, dim
    "Grime": ((0.20, 0.19, 0.17), 0, 1, 0.9, 0.1),
    "GrimeWall": ((0.28, 0.26, 0.23), 0, 1, 0.9, 0.1),
    "Grate": ((0.16, 0.16, 0.15), 0, 1, 0.6, 0.6),
    "Rust": ((0.40, 0.20, 0.10), 0, 1, 0.9, 0.3),
    "Pipe": ((0.30, 0.27, 0.22), 0, 1, 0.5, 0.6),
    "PipeCopper": ((0.50, 0.30, 0.18), 0, 1, 0.4, 0.7),
    "Hazard": ((0.80, 0.60, 0.10), 0, 1, 0.7, 0.0),
    "Steam": ((0.85, 0.87, 0.88), 0.4, 0.25, 0.9, 0.0),
    # the views (render only: space is the game's sky shader)
    "Planet": ((0.55, 0.36, 0.22), 0, 1, 0.9, 0.0),
    "GasGiant": ((0.72, 0.58, 0.40), 0, 1, 0.9, 0.0),
    "GasRing": ((0.80, 0.72, 0.58), 0, 0.6, 0.9, 0.0),
}
PALETTE.update({
    # our own textures (tools/outpost42_textures.py): deck plating and wall panels tinted, facades and screens lit
    "Deck": ((0.78, 0.80, 0.82), 0, 1, 0.35, 0.1),                 # the city's deck (Synty platform grey-white)
    "DeckBlue": ((0.46, 0.55, 0.64), 0, 1, 0.35, 0.2),             # the hangar's (Synty platform blue-grey)
    "DeckMarble": ((0.24, 0.24, 0.27), 0, 1, 0.15, 0.2),           # the Spire's polished dark
    "FacadeA": ((1.0, 1.0, 1.0), 1.6, 1, 0.3, 0.0),
    "FacadeB": ((1.0, 1.0, 1.0), 1.4, 1, 0.4, 0.0),
    "Screen": ((1.0, 1.0, 1.0), 2.2, 1, 0.2, 0.0),
    "ShopGlow": ((1.0, 1.0, 1.0), 1.2, 1, 0.4, 0.0),
    "ForceField": ((0.25, 0.55, 1.0), 0.35, 0.06, 0.05, 0.0),
    "Porthole": ((0.55, 0.80, 0.95), 0, 0.10, 0.02, 0.0),
})
PALETTE.update({
    # stage 1c, neon: sign tubes and holograms on transparency (animate-ready: Godot swaps these materials, by name, for
    # flicker / scroll shaders -- docs/OUTPOST42.md)
    "Neon": ((1.0, 1.0, 1.0), 10.0, 1, 0.3, 0.0),
    "NeonV": ((1.0, 1.0, 1.0), 10.0, 1, 0.3, 0.0),
    "NeonFlicker": ((1.0, 1.0, 1.0), 8.0, 1, 0.3, 0.0),
    "NeonFlickerV": ((1.0, 1.0, 1.0), 8.0, 1, 0.3, 0.0),
    "HoloAd": ((1.0, 1.0, 1.0), 2.6, 0.55, 0.3, 0.0),
    "HoloLogo": ((1.0, 1.0, 1.0), 4.0, 1, 0.3, 0.0),
    "FacadeIce": ((0.62, 0.80, 1.15), 1.5, 1, 0.2, 0.1),
    "FacadeC": ((1.0, 1.0, 1.0), 1.5, 1, 0.4, 0.0),
    "Puddle": ((0.02, 0.025, 0.035), 0, 1, 0.02, 0.0),
    "Glow_Bio": ((0.30, 1.0, 0.75), 6.0, 1, 0.5, 0.0),
    "Drone": ((0.20, 0.22, 0.26), 0, 1, 0.3, 0.7),
})
TEXDIR = r"C:\Dev\hollowfront3d\assets\models\zones\outpost42"
NEON_MATS = {"Neon": ("T_O42_Neon.png", "h"), "NeonFlicker": ("T_O42_Neon.png", "h"), "HoloLogo": ("T_O42_Neon.png", "h"),
             "NeonV": ("T_O42_NeonV.png", "v"), "NeonFlickerV": ("T_O42_NeonV.png", "v")}
# material -> (texture, metres per tile (box-mapped faces), lit by the texture?)
TEXTURED = {
    "Floor": ("T_O42_Deck.png", 4.0, False), "FloorDark": ("T_O42_Deck.png", 4.0, False), "Deck": ("T_O42_Deck.png", 4.0, False),
    "DeckBlue": ("T_O42_Deck.png", 5.0, False), "DeckMarble": ("T_O42_Deck.png", 6.0, False),
    "Hull": ("T_O42_Hull.png", 4.0, False), "HullWarm": ("T_O42_Hull.png", 4.0, False), "HullMid": ("T_O42_Hull.png", 4.0, False),
    "HullDark": ("T_O42_Hull.png", 4.0, False), "White": ("T_O42_Hull.png", 4.0, False), "MedWhite": ("T_O42_Hull.png", 4.0, False),
    "GrimeWall": ("T_O42_Hull.png", 3.0, False), "Grime": ("T_O42_Deck.png", 3.0, False),
    "FacadeA": ("T_O42_FacadeA.png", None, True), "FacadeB": ("T_O42_FacadeB.png", None, True),
    "Screen": ("T_O42_Screens.png", None, True), "ShopGlow": ("T_O42_Screens.png", None, True),
    "HoloAd": ("T_O42_Screens.png", None, True), "FacadeC": ("T_O42_FacadeC.png", None, True),
    "FacadeIce": ("T_O42_FacadeA.png", None, True),
}
MATS = {}


def _lin(c):
    return tuple(x ** 2.2 for x in c)


def _image_node(nt, fname):
    img = bpy.data.images.load(os.path.join(TEXDIR, fname), check_existing=True)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Linear"
    return tex


def mat(name):
    """Our material `name` (O42_<name>): a flat colour, or one of our textures (tinted, or lit for facades / screens)."""
    if name in MATS:
        return MATS[name]
    have = bpy.data.materials.get("O42_" + name)
    if have:
        MATS[name] = have
        return have
    col, emit, alpha, rough, metal = PALETTE[name]
    m = bpy.data.materials.new("O42_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*_lin(col), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if name in NEON_MATS:
        # a neon tube / hologram on transparency: the texture's colour glows, its alpha cuts the shape out
        tex = _image_node(nt, NEON_MATS[name][0])
        bsdf.inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1.0)
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Emission Strength"].default_value = emit
        emit = 0
        try:
            m.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            m.blend_method = "BLEND"
        m.use_backface_culling = True                       # (one-sided: a two-sided sign is two quads, each reading right)
        m["o42_anim"] = {"Neon": "", "NeonV": "", "NeonFlicker": "flicker", "NeonFlickerV": "flicker", "HoloLogo": "pulse"}[name]
    elif name in TEXTURED:
        fname, _, lit = TEXTURED[name]
        tex = _image_node(nt, fname)
        if lit:
            src = tex.outputs["Color"]
            if col != (1.0, 1.0, 1.0):                       # (a tinted variant: the cold corporate facade)
                mul = nt.nodes.new("ShaderNodeMix")
                mul.data_type = "RGBA"
                mul.blend_type = "MULTIPLY"
                mul.inputs[0].default_value = 1.0
                nt.links.new(tex.outputs["Color"], mul.inputs[6])
                mul.inputs[7].default_value = (*col, 1.0)
                src = mul.outputs[2]
            nt.links.new(src, bsdf.inputs["Base Color"])
            nt.links.new(src, bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emit
            emit = 0
            if name == "HoloAd":
                m["o42_anim"] = "scroll"
        else:
            mul = nt.nodes.new("ShaderNodeMix")
            mul.data_type = "RGBA"
            mul.blend_type = "MULTIPLY"
            mul.inputs[0].default_value = 1.0
            nt.links.new(tex.outputs["Color"], mul.inputs[6])
            mul.inputs[7].default_value = (*_lin(col), 1.0)
            nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = (*_lin(col), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    if alpha < 1:
        bsdf.inputs["Alpha"].default_value = alpha
        m.use_backface_culling = name == "HoloAd"
        try:
            m.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            m.blend_method = "BLEND"
        m.use_backface_culling = False
    m.diffuse_color = (*_lin(col), alpha)
    MATS[name] = m
    return m


def _vc_mat(name, emissive):
    """A material whose colour is the per-face colour attribute "Col" (the pack pieces)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    if emissive:
        nt.links.new(ca.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 5.0
    return m


# ------------------------------------------------------------------ building meshes
class Part:
    """A mesh being built: shapes, each with a material; finish() makes the flat-shaded object."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []
        self.uvs = {}                    # face -> [(u, v)] per corner (screens, facades); the rest box-mapped

    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _op(self, fn, m, **kw):
        before = set(self.bm.faces)
        fn(self.bm, **kw)
        i = self.mi(m)
        for f in self.bm.faces:
            if f not in before:
                f.material_index = i

    def poly(self, pts, m, uv=None):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.material_index = self.mi(m)
        if uv is not None:
            self.uvs[f] = uv
        return f

    def screen(self, c, facing, w, h, cell, m="Screen"):
        """A screen (w x h) centred at c, facing `facing` (xy or xyz), showing atlas cell `cell` (screens.json)."""
        f = Vector(facing).normalized()
        up = Z if abs(f.z) < 0.9 else Vector((0, 1, 0))
        right = up.cross(f).normalized()
        up = f.cross(right).normalized()
        c = Vector(c)
        pts = [c - right * w / 2 - up * h / 2, c + right * w / 2 - up * h / 2, c + right * w / 2 + up * h / 2, c - right * w / 2 + up * h / 2]
        u0, v0, u1, v1 = screen_uv(cell)
        return self.poly(pts, m, uv=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    def neon(self, c, facing, w, cell, m=None, vertical=False, double=False):
        """A neon sign w wide (its height from the cell's aspect: 512 x 192, or 128 x 512 for a vertical one),
        centred at c, facing `facing`, showing neon cell `cell` (neon.json)."""
        m = m or ("NeonV" if vertical else "Neon")
        f = Vector(facing).normalized()
        up = Z if abs(f.z) < 0.9 else Vector((0, 1, 0))
        right = up.cross(f).normalized()
        up = f.cross(right).normalized()
        h = w * (4.0 if vertical else 192.0 / 512.0)
        c = Vector(c)
        pts = [c - right * w / 2 - up * h / 2, c + right * w / 2 - up * h / 2, c + right * w / 2 + up * h / 2, c - right * w / 2 + up * h / 2]
        u0, v0, u1, v1 = neon_uv(cell, vertical)
        if double:
            self.neon(c - f * 0.02, -f, w, cell, m, vertical)
        return self.poly(pts, m, uv=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    def facade(self, a, b, z0, z1, outward, m="FacadeA", uoff=0.0, voff=0.0, bay=12.0, storey=14.4):
        """A lit facade quad on a wall a..b (xy), z0..z1, facing `outward`: the window texture tiles every `bay`
        metres along and `storey` up."""
        a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
        if (b - a).cross(Z).dot(Vector((outward[0], outward[1], 0))) < 0:
            a, b = b, a
        L = (b - a).length
        pts = [Vector((a.x, a.y, z0)), Vector((b.x, b.y, z0)), Vector((b.x, b.y, z1)), Vector((a.x, a.y, z1))]
        u1 = uoff + L / bay
        v1 = voff + (z1 - z0) / storey
        return self.poly(pts, m, uv=[(uoff, voff), (u1, voff), (u1, v1), (uoff, v1)])

    def quad2(self, a, b, z0, z1, m, flip=False):
        """A vertical wall quad from a to b (xy), z0..z1, facing left of a->b (or right with flip)."""
        p = [(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)]
        self.poly(p[::-1] if flip else p, m)

    def box(self, c, s, m, yaw=0.0):
        mtx = Matrix.Translation(c) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))
        self._op(bmesh.ops.create_cube, m, size=1.0, matrix=mtx)

    def slab(self, x0, y0, x1, y1, z0, z1, m):
        self.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), m)

    def cyl(self, c, r0, r1, h, m, seg=12, axis=None):
        """A capped prism of `seg` sides from c (its base centre) up `h` (or along `axis`), radius r0 -> r1."""
        d = Vector(axis).normalized() if axis else Z
        rot = Z.rotation_difference(d).to_matrix().to_4x4()
        mtx = Matrix.Translation(Vector(c) + d * (h / 2)) @ rot
        self._op(bmesh.ops.create_cone, m, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=h, matrix=mtx)

    def beam(self, a, b, t, m, t2=None):
        a, b = Vector(a), Vector(b)
        d = b - a
        rot = Z.rotation_difference(d.normalized()).to_matrix().to_4x4()
        self._op(bmesh.ops.create_cube, m, size=1.0, matrix=Matrix.Translation((a + b) / 2) @ rot @ Matrix.Diagonal((t, t2 or t, d.length, 1.0)))

    def ball(self, c, r, m, subd=2, squash=1.0):
        self._op(bmesh.ops.create_icosphere, m, subdivisions=subd, radius=1.0, matrix=Matrix.Translation(c) @ Matrix.Diagonal((r, r, r * squash, 1.0)))

    def sector(self, c, r0, r1, a0, a1, z0, z1, m, seg=None, m_top=None, m_side=None, top=True, bottom=True, inner=True, outer=True, ends=True):
        """A ring sector (annulus piece) round c from angle a0 to a1 (radians), radii r0..r1, z0..z1 -- floors, walls,
        balconies. m_top: its top face's material (a floor's)."""
        seg = seg or max(2, int(abs(a1 - a0) * max(r1, 1.0) / 6.0))
        cx, cy = c[0], c[1]
        P = lambda r, a, z: (cx + r * math.cos(a), cy + r * math.sin(a), z)
        for i in range(seg):
            b0, b1 = a0 + (a1 - a0) * i / seg, a0 + (a1 - a0) * (i + 1) / seg
            if top:
                self.poly([P(r0, b0, z1), P(r1, b0, z1), P(r1, b1, z1), P(r0, b1, z1)], m_top or m)
            if bottom:
                self.poly([P(r0, b1, z0), P(r1, b1, z0), P(r1, b0, z0), P(r0, b0, z0)], m)
            if outer:
                self.poly([P(r1, b0, z0), P(r1, b1, z0), P(r1, b1, z1), P(r1, b0, z1)], m_side or m)
            if inner and r0 > 0.01:
                self.poly([P(r0, b1, z0), P(r0, b0, z0), P(r0, b0, z1), P(r0, b1, z1)], m_side or m)
        if ends:
            self.poly([P(r0, a0, z0), P(r1, a0, z0), P(r1, a0, z1), P(r0, a0, z1)][::-1], m_side or m)
            self.poly([P(r0, a1, z0), P(r1, a1, z0), P(r1, a1, z1), P(r0, a1, z1)], m_side or m)

    def finish(self, coll, name=None, nocol=False, roof=False, glass=False):
        nm = (name or self.name) + ("_NoCol" if nocol else "")
        # UVs: the explicit ones (screens, facades); every other face box-mapped in metres (its material's tile size)
        uvl = self.bm.loops.layers.uv.new("UVMap")
        self.bm.normal_update()
        for f in self.bm.faces:
            if f in self.uvs:
                for l, uv in zip(f.loops, self.uvs[f]):
                    l[uvl].uv = uv
                continue
            mname = self.mats[f.material_index] if f.material_index < len(self.mats) else ""
            s = (TEXTURED.get(mname, (None, 4.0, False))[1] or 4.0)
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops:
                p = l.vert.co
                if ax == 2:
                    l[uvl].uv = (p.x / s, p.y / s)
                elif ax == 0:
                    l[uvl].uv = (p.y / s, p.z / s)
                else:
                    l[uvl].uv = (p.x / s, p.z / s)
        me = bpy.data.meshes.new(nm)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(mat(m))
        for p in me.polygons:
            p.use_smooth = False
        ob = bpy.data.objects.new(nm, me)
        coll.objects.link(ob)
        if roof:
            ob["o42_roof"] = True                # (hidden for the top-down map)
        if glass:
            ob.visible_shadow = False
        return ob


# ------------------------------------------------------------------ the pack, clean
_IMG = {}


def _image(rel):
    if rel not in _IMG:
        img = bpy.data.images.load(os.path.join(SFW, "Textures", rel), check_existing=True)
        w, h = img.size
        _IMG[rel] = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
        bpy.data.images.remove(img)
    return _IMG[rel]


def _sample(px, u, v):
    h, w = px.shape[:2]
    return px[min(max(int((v % 1.0) * h), 0), h - 1), min(max(int((u % 1.0) * w), 0), w - 1)]


def _glow(rgb):
    """A pack emissive swatch -> our cyan or amber (warm ones amber)."""
    r, g, b = [c ** (1 / 2.2) for c in rgb[:3]]
    hue, sat, val = colorsys.rgb_to_hsv(r, g, b)
    deg = hue * 360.0
    warm = sat < 0.25 or deg < 70 or deg > 300
    return _lin(AMBER if warm else CYAN)


## Pack models the import's "over 60 m means centimetres" rule shrank 100 x: they really are that big (metres).
FIX_SCALE = {"Bld_Corp_LandingPad_01": 1.0, "Bld_Corp_LandingPad_03": 1.0, "Bld_LaunchPad_01": 1.0, "Bld_LaunchPad_02": 1.0,
             "Bld_Pod_Research_05": 1.0, "Bld_Pod_Research_06": 1.0}


def pack(name, grime=False, fix_scale=None):
    """The clean converted mesh of pack model `name` ("Bld_Door_Double_01", without SM_): O42_<name> (or
    O42G_<name>, the Underdecks' grimy one). Base centre at the origin, metres, +Z up."""
    key = ("O42G_" if grime else "O42_") + name
    have = bpy.data.meshes.get(key)
    if have:
        return have
    path = os.path.join(SFW, "Models", "SM_" + name + ".fbx")
    assert os.path.exists(path), "not in the pack: " + path
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, use_custom_normals=False)
    objs = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    for o in objs:
        if o.type != "MESH":
            continue
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        tmp.transform(o.matrix_world)
        me_tmp = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me_tmp)
        tmp.free()
        bm.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    size = hi - lo
    s = fix_scale or FIX_SCALE.get(name) or (0.01 if max(size) > 60.0 else 1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))), verts=bm.verts)
    tex = _image("Alts/PolygonScifiWorlds_Texture_01_A.png")
    mask = _image("Emissive/Emissive_Mask.png")
    uv = bm.loops.layers.uv.active
    col = bm.loops.layers.float_color.new("Col")
    rng = random.Random(hash(name) & 0xFFFF)
    foliage = any(k in name for k in ("Tree", "Plant", "Palm", "Fern", "Shrub"))
    for f in bm.faces:
        f.smooth = False
        if uv is not None:
            u = sum(l[uv].uv.x for l in f.loops) / len(f.loops)
            v = sum(l[uv].uv.y for l in f.loops) / len(f.loops)
            rgb = _sample(tex, u, v)
            em = _sample(mask, u, v)[0] > 0.5
        else:
            rgb, em = (0.3, 0.3, 0.3, 1.0), False
        if em:
            c = _glow(rgb)
            f.material_index = 1
        else:
            c = tuple(float(x) for x in rgb[:3])
            f.material_index = 0
            if foliage and sum(c) / 3 > 0.55:
                # (the pack's trees and plants: their leaf faces sample near-white from this atlas -- a leaf green,
                # varied per face)
                g = rng.uniform(0.75, 1.15)
                c = (0.06 * g, 0.20 * g, 0.05 * g)
            if grime:
                # (the Underdecks: darker, browner, dirtier towards the floor, per-face variation)
                k = rng.uniform(0.45, 0.7) * (0.75 if f.calc_center_median().z < 0.6 else 1.0)
                c = (c[0] * k + 0.03, c[1] * k * 0.95 + 0.02, c[2] * k * 0.85)
        for l in f.loops:
            l[col] = (*c, 1.0)
    for layer in list(bm.loops.layers.uv):          # (the atlas UVs kept -- the game samples the pack atlas with them;
        if layer != uv:                              # "Col" stays as the face's flat swatch for Blender's previews)
            bm.loops.layers.uv.remove(layer)
    me = bpy.data.meshes.new(key)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(_vc_mat("O42_Pack", False))
    me.materials.append(_vc_mat("O42_PackGlow", True))
    if me.uv_layers:
        me.uv_layers[0].name = "UVMap"
    me["sfw_source"] = name
    me["size"] = [round(c * s, 3) for c in size]
    return me


_SCREENS = None


def screen_uv(cell):
    """The atlas rectangle (u0, v0, u1, v1) of screen cell `cell` (a name from screens.json, or an index)."""
    global _SCREENS
    if _SCREENS is None:
        import json
        with open(os.path.join(TEXDIR, "screens.json")) as fh:
            _SCREENS = json.load(fh)
    i = _SCREENS["cells"][cell] if isinstance(cell, str) else int(cell)
    cols, rows = _SCREENS["cols"], _SCREENS["rows"]
    c, r = i % cols, i // cols
    return c / cols, 1.0 - (r + 1) / rows, (c + 1) / cols, 1.0 - r / rows


_NEON = None


def neon_uv(cell, vertical=False):
    """The neon atlas rectangle of cell `cell` (neon.json: "h" signs, "v" vertical ones)."""
    global _NEON
    if _NEON is None:
        import json
        with open(os.path.join(TEXDIR, "neon.json")) as fh:
            _NEON = json.load(fh)
    t = _NEON["v" if vertical else "h"]
    i = t["cells"][cell]
    c, r = i % t["cols"], i // t["cols"]
    return c / t["cols"], 1.0 - (r + 1) / t["rows"], (c + 1) / t["cols"], 1.0 - r / t["rows"]


def neon_cells(vertical=False):
    neon_uv("v_bar" if vertical else "bar", vertical)
    return list(_NEON["v" if vertical else "h"]["cells"])


def screen_cells(prefix=""):
    screen_uv(0)
    return [k for k in _SCREENS["cells"] if k.startswith(prefix)]


_PANEL = {}


def pack_panel(name):
    """The pack model's glowing panel (its largest flat patch of emissive faces), in its own space:
    (centre, facing, width, height) or None -- where a screen's content goes."""
    if name in _PANEL:
        return _PANEL[name]
    me = pack(name)
    groups = {}
    for p in me.polygons:
        if p.material_index != 1 or p.area < 1e-4:
            continue
        k = tuple(round(c, 1) for c in p.normal)
        groups.setdefault(k, []).append(p)
    if not groups:
        _PANEL[name] = None
        return None
    k = max(groups, key=lambda g: sum(p.area for p in groups[g]))
    n = Vector(k).normalized()
    up = Z if abs(n.z) < 0.9 else Vector((0, 1, 0))
    right = up.cross(n).normalized()
    up = n.cross(right).normalized()
    pts = [me.vertices[v].co for p in groups[k] for v in p.vertices]
    us = [p.dot(right) for p in pts]
    vs = [p.dot(up) for p in pts]
    ds = [p.dot(n) for p in pts]
    c = right * ((min(us) + max(us)) / 2) + up * ((min(vs) + max(vs)) / 2) + n * (max(ds) + 0.015)
    _PANEL[name] = (c, n, max(us) - min(us), max(vs) - min(vs))
    return _PANEL[name]


def screen_on(part, ob, cell):
    """Content on placed pack object `ob`'s glowing panel (into `part`, world space)."""
    pn = pack_panel(ob.data.get("sfw_source", ""))
    if pn is None or pn[2] < 0.2 or pn[3] < 0.2:
        return False
    M = Matrix.Translation(ob.location) @ Matrix.Rotation(ob.rotation_euler.z, 4, "Z") @ Matrix.Diagonal((*ob.scale, 1.0))
    c = M @ pn[0]
    n = (M.to_3x3() @ pn[1]).normalized()
    s = ob.scale.x
    part.screen(c, n, pn[2] * s, pn[3] * s, cell)
    ob["screened"] = True
    return True


def size_of(name, grime=False):
    return Vector(pack(name, grime)["size"])


def place(name, coll, at, yaw=0.0, scale=1.0, label=None, grime=False, nocol=True, fit=None):
    """A placement of pack model `name` at `at` (its base centre), yaw in DEGREES. fit=(axis, metres): scaled so its
    size along that axis (0 x, 1 y, 2 z) is that. scale may be a 3-vector (non-uniform)."""
    me = pack(name, grime)
    if fit:
        scale = fit[1] / max(me["size"][fit[0]], 1e-4)
    nm = (label or name) + ("_NoCol" if nocol else "")
    ob = bpy.data.objects.new(nm, me)
    ob.location = at
    ob.rotation_euler = (0, 0, math.radians(yaw))
    ob.scale = tuple(scale) if isinstance(scale, (tuple, list, Vector)) else (scale, scale, scale)
    coll.objects.link(ob)
    return ob


# ------------------------------------------------------------------ instancing (geometry nodes -> glTF GPU instancing)
# The many repeats (floor tiles, railing sections) are one object per district and kind: a cloud of points whose
# geometry-nodes modifier instances a pack mesh on each, its yaw and scale per point. The glTF exporter writes
# EXT_mesh_gpu_instancing (export_gpu_instances), which Godot imports as a MultiMesh: one draw call.
_LIB = {}
_IGROUP = None


def _library_object(me):
    if me.name in _LIB:
        return _LIB[me.name]
    lib = collection("O42_Library")
    lib["library"] = True
    ob = bpy.data.objects.new("LIB_" + me.name, me)
    lib.objects.link(ob)
    ob.hide_render = True
    ob.hide_viewport = True
    _LIB[me.name] = ob
    return ob


_IGROUPS = {}


def _instance_group(src):
    """The node group instancing library object src on a point cloud's points (one group per source object: the
    Object Info node holds it -- a modifier's object input will not take one from Python here)."""
    if src.name in _IGROUPS:
        return _IGROUPS[src.name]
    ng = bpy.data.node_groups.new("O42_Instance_" + src.name, "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    n = ng.nodes
    gi, go = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
    info = n.new("GeometryNodeObjectInfo")
    inst = n.new("GeometryNodeInstanceOnPoints")
    rot = n.new("GeometryNodeInputNamedAttribute")
    rot.data_type = "FLOAT_VECTOR"
    rot.inputs["Name"].default_value = "rot"
    scl = n.new("GeometryNodeInputNamedAttribute")
    scl.data_type = "FLOAT_VECTOR"
    scl.inputs["Name"].default_value = "scl"
    L = ng.links
    info.inputs["Object"].default_value = src
    L.new(gi.outputs[0], inst.inputs["Points"])
    L.new(info.outputs["Geometry"], inst.inputs["Instance"])
    L.new(rot.outputs["Attribute"], inst.inputs["Rotation"])
    L.new(scl.outputs["Attribute"], inst.inputs["Scale"])
    L.new(inst.outputs["Instances"], go.inputs[0])
    _IGROUPS[src.name] = ng
    return ng


def instancer(coll, name, pack_name, xforms, grime=False):
    """One object instancing pack model `pack_name` at every (location, yaw degrees, scale (x, y, z)) in xforms."""
    if not xforms:
        return None
    src = _library_object(pack(pack_name, grime))
    me = bpy.data.meshes.new(name + "_points")
    me.vertices.add(len(xforms))
    me.vertices.foreach_set("co", [c for x in xforms for c in x[0]])
    rot = me.attributes.new("rot", "FLOAT_VECTOR", "POINT")
    rot.data.foreach_set("vector", [c for x in xforms for c in (0.0, 0.0, math.radians(x[1]))])
    scl = me.attributes.new("scl", "FLOAT_VECTOR", "POINT")
    scl.data.foreach_set("vector", [c for x in xforms for c in x[2]])
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    mod = ob.modifiers.new("Instances", "NODES")
    mod.node_group = _instance_group(src)
    ob["instances_of"] = pack_name
    ob["instance_count"] = len(xforms)
    return ob


# ------------------------------------------------------------------ signs, lights, markers
def text_mesh(body, size, coll, name, at, yaw=0.0, m="Sign", extrude=0.0, align="CENTER", rot_x=90.0):
    """Lit lettering as a mesh (glTF has no text), upright facing -Y rotated by yaw (degrees). Flat and coarse
    (resolution 2, no extrusion): the glyphs' curves at Blender's default resolution and extruded made the city's
    signs ~340k triangles."""
    cu = bpy.data.curves.new(name + "_txt", "FONT")
    cu.body = body
    cu.align_x = align
    cu.align_y = "CENTER"
    cu.size = size
    cu.extrude = extrude
    cu.resolution_u = 2
    tmp = bpy.data.objects.new(name + "_tmp", cu)
    coll.objects.link(tmp)
    tmp.rotation_euler = (math.radians(rot_x), 0, 0)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    me.transform(Matrix.Rotation(math.radians(rot_x), 4, "X"))
    bpy.data.objects.remove(tmp, do_unlink=True)
    bpy.data.curves.remove(cu)
    me.materials.clear()
    me.materials.append(mat(m))
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name + "_NoCol", me)
    ob.location = at
    ob.rotation_euler = (0, 0, math.radians(yaw))
    coll.objects.link(ob)
    return ob


def sign(coll, name, body, at, yaw=0.0, size=2.0, m="Sign", plate="HullDark", pad=0.8, sub=None, posts=0.0):
    """A district / building name sign: lit letters on a dark plate, facing -Y rotated by yaw (degrees); `sub` a
    smaller second line; `posts` > 0 stands it on two posts that tall."""
    w = max(len(body) * size * 0.62, len(sub or "") * size * 0.33) + pad * 2
    h = size * (1.0 + (0.7 if sub else 0.0)) + pad * 1.4
    p = Part(name + "_Plate")
    p.box((0, 0.12, 0), (w, 0.22, h), plate)
    p.box((0, 0.0, h / 2 - 0.08), (w, 0.06, 0.12), "Strip_Cyan" if m != "SignCyan" else "Strip_Amber")
    if posts > 0:
        for sx in (-1, 1):
            p.box((sx * (w / 2 - 0.4), 0.12, -h / 2 - posts / 2), (0.3, 0.3, posts), "HullMid")
    ob = p.finish(coll, nocol=posts <= 0)
    ob.location = at
    ob.rotation_euler = (0, 0, math.radians(yaw))
    y0 = size * 0.35 if sub else 0.0
    t = text_mesh(body, size, coll, name + "_Text", (0, 0, 0), m=m)
    t.parent = ob
    t.location = (0, -0.02, y0)
    if sub:
        s2 = text_mesh(sub, size * 0.42, coll, name + "_Sub", (0, 0, 0), m="Window_Cool")
        s2.parent = ob
        s2.location = (0, -0.02, -size * 0.55)
    return ob


def lamp(coll, name, at, energy=800.0, color=(1.0, 0.78, 0.55), radius=0.3, kind="POINT", size=None, rot=None):
    """A light the game keeps (glTF punctual light; warm by default)."""
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    # (shadows only from the big lights and the suns: small spill lights cast none -- cheaper in the game too)
    ld.use_shadow = kind == "SUN" or energy >= 20000
    if kind in ("POINT", "SPOT"):
        ld.shadow_soft_size = radius
    if kind == "AREA" and size:
        ld.size = size
    ob = bpy.data.objects.new(name, ld)
    ob.location = at
    if rot:
        ob.rotation_euler = rot
    coll.objects.link(ob)
    return ob


def marker(coll, name, at, yaw=0.0, size=1.0, kind="ARROWS", **props):
    """A named empty the game reads, facing its +Y (Blender +Y = Godot -Z, a node's forward), yaw in degrees
    (0 = facing north / +Y)."""
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = kind
    e.empty_display_size = size
    e.location = at
    e.rotation_euler = (0, 0, math.radians(yaw))
    for k, v in props.items():
        e[k] = v
    coll.objects.link(e)
    return e


def collection(name, parent=None):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c


def polar(r, deg, z=0.0, c=(0.0, 0.0)):
    a = math.radians(deg)
    return Vector((c[0] + r * math.cos(a), c[1] + r * math.sin(a), z))
