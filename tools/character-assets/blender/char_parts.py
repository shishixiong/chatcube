# -*- coding: utf-8 -*-
"""char_parts —— 角色部件注册表。

身体、帽子、眼镜的造型在这里；脸和头发分别在 char_face.py、char_hair.py。
想加一个新款式：写一个 build_xxx(name) 函数（用 char_kit.Part 的基本体拼出来），
在 VARIANT_SETS 对应集合的 variants 里加一行。骨架、清单、导出、预览都会自动带上它。

坐标约定：Z 向上，角色面朝 -Y（Blender 正面视图），角色左手边是 +X。
"""
import math

import bpy
from mathutils import Quaternion, Vector

from char_face import (BROWS, DEFAULT_EXPRESSION, EXPRESSIONS, EYES, MOUTHS, build_brow, build_eye,
                       build_mouth, build_nose)
from char_hair import (build_hair_bob, build_hair_bun, build_hair_long, build_hair_long_back,
                       build_hair_ponytail, build_hair_short, build_hair_twin_tails)
from char_head import HEAD_C, HEAD_R, M, PALETTE, face_anchor, face_pt, init_materials, plain
from char_kit import Part

__all__ = ["PALETTE", "M", "init_materials", "HEAD_C", "HEAD_R", "JOINTS", "side", "face_pt", "face_anchor",
           "BASE_PARTS", "VARIANT_SETS", "EXPRESSIONS", "DEFAULT_EXPRESSION", "LABELS", "SLOTS",
           "variant_nodes", "build_base_parts", "build_variants", "build_slots"]

# ----------------------------------------------------------------- 骨架尺寸
JOINTS = {
    "shoulder": Vector((0.165, 0.0, 0.73)),
    "elbow": Vector((0.205, 0.0, 0.60)),
    "wrist": Vector((0.235, 0.0, 0.48)),
    "hip": Vector((0.085, 0.0, 0.41)),
    "knee": Vector((0.085, 0.0, 0.24)),
    "ankle": Vector((0.085, 0.0, 0.075)),
}


def side(v, sg):
    """把左侧（+X）关节镜像到另一侧。"""
    return Vector((v.x * sg, v.y, v.z))


# ----------------------------------------------------------------- 基础部件
def build_head(name):
    return Part(name).sphere(HEAD_C, HEAD_R, M["skin"], segs=32, rings=16).finish()


def build_ear(name, sg):
    p, n, rot, _, _ = face_anchor(90 * sg, -2, 0.012)
    part = Part(name)
    part.sphere(p, (0.042, 0.028, 0.060), M["skin"], rot)
    part.sphere(p + n * 0.016, (0.026, 0.016, 0.038), M["skin_shade"], rot)  # 耳窝
    return part.finish()


def build_cheek(name, sg):
    p, n, rot, _, _ = face_anchor(40 * sg, -17, -0.006)
    return Part(name).sphere(p, (0.040, 0.012, 0.028), M["cheek"], rot).finish()


def build_neck(name):
    return Part(name).capsule((0, 0, 0.755), (0, 0, 0.87), 0.05, 0.05, M["skin"]).finish()


def build_torso(name):
    part = Part(name)
    prof = [(0.0, 0.445), (0.165, 0.447), (0.178, 0.46), (0.180, 0.52), (0.174, 0.60),
            (0.160, 0.68), (0.130, 0.735), (0.085, 0.765), (0.045, 0.78), (0.0, 0.785)]
    part.lathe(prof, M["shirt"], segs=28, sy=0.74)
    part.torus((0, 0, 0.772), 0.072, 0.058, 0.018, M["shirt_trim"], segs=24)  # 领子
    part.star((0, -0.129, 0.615), 0.058, 0.025, 0.016, M["star"])  # 胸前小星星
    return part.finish()


def build_pelvis(name):
    prof = [(0.0, 0.335), (0.09, 0.338), (0.145, 0.36), (0.163, 0.40), (0.165, 0.44),
            (0.160, 0.47), (0.0, 0.48)]
    return Part(name).lathe(prof, M["shorts"], segs=28, sy=0.78).finish()


def build_arm_upper(name, sg):
    s, e = side(JOINTS["shoulder"], sg), side(JOINTS["elbow"], sg)
    d = (e - s).normalized()
    hem = s + (e - s) * 0.70
    part = Part(name)
    part.capsule(s, e, 0.045, 0.042, M["skin"])
    part.capsule(s, hem, 0.053, 0.050, M["shirt"])  # 短袖
    part.torus(hem, 0.050, 0.050, 0.011, M["shirt_trim"], rot=d.to_track_quat("Z", "Y"), segs=16, tsegs=6)
    return part.finish()


def build_arm_lower(name, sg):
    e, w = side(JOINTS["elbow"], sg), side(JOINTS["wrist"], sg)
    return Part(name).capsule(e, w, 0.043, 0.040, M["skin"]).finish()


def build_hand(name, sg):
    e, w = side(JOINTS["elbow"], sg), side(JOINTS["wrist"], sg)
    c = w + (w - e).normalized() * 0.045
    part = Part(name)
    part.sphere(c, (0.050, 0.044, 0.055), M["skin"])
    part.sphere(c + Vector((-sg * 0.012, -0.040, 0.012)), (0.018, 0.020, 0.022), M["skin"])  # 拇指
    return part.finish()


def build_leg_upper(name, sg):
    h, k = side(JOINTS["hip"], sg), side(JOINTS["knee"], sg)
    hem = h + (k - h) * 0.52
    d = (k - h).normalized()
    part = Part(name)
    part.capsule(h, k, 0.062, 0.054, M["skin"])
    part.capsule(h + Vector((0, 0, 0.01)), hem, 0.075, 0.071, M["shorts"])  # 裤腿
    part.torus(hem, 0.071, 0.071, 0.010, M["shorts_trim"], rot=d.to_track_quat("Z", "Y"), segs=16, tsegs=6)
    return part.finish()


def build_leg_lower(name, sg):
    k, a = side(JOINTS["knee"], sg), side(JOINTS["ankle"], sg)
    part = Part(name)
    part.capsule(k, a, 0.053, 0.046, M["skin"])
    part.capsule(k + (a - k) * 0.5, a, 0.051, 0.050, M["sock"])  # 袜子
    return part.finish()


def build_foot(name, sg):
    x = JOINTS["ankle"].x * sg
    part = Part(name)
    part.sphere((x, -0.040, 0.052), (0.058, 0.105, 0.046), M["shoe"])
    part.sphere((x, -0.040, 0.018), (0.060, 0.108, 0.018), M["sole"])  # 鞋底
    part.sphere((x, -0.108, 0.045), (0.047, 0.042, 0.034), M["sole"])  # 鞋头
    return part.finish()


# ----------------------------------------------------------------- 帽子 / 眼镜
def _hat_shell(sx=1.14, sy=1.14, sz=1.20, lift=0.010):
    """帽壳要比发壳（侧面 1.08~1.09、顶部 1.13）再大一圈，不然头发会从帽顶穿出来。"""
    return HEAD_C + Vector((0.0, 0.0, lift)), (HEAD_R[0] * sx, HEAD_R[1] * sy, HEAD_R[2] * sz)


def build_hat_cap(name):
    part = Part(name)
    c, radii = _hat_shell()
    part.dome(c, radii, plain(42, 30, 24), M["hat_red"], segs=64, rows=7, rim=(HEAD_C, HEAD_R))
    part.sphere((0.0, -0.285, 1.283), (0.20, 0.135, 0.016), M["hat_red"],
                Quaternion((1, 0, 0), math.radians(14)), segs=24, rings=8)  # 帽檐
    part.sphere((0.0, 0.0, c.z + radii[2] + 0.004), (0.024, 0.024, 0.016), M["hat_trim"])
    return part.finish()


def build_hat_beanie(name):
    part = Part(name)
    c, radii = _hat_shell(1.15, 1.15, 1.21)
    el_deg = 31.0
    part.dome(c, radii, plain(el_deg, el_deg, el_deg), M["hat_teal"], segs=64, rows=7, rim=(HEAD_C, HEAD_R))
    el = math.radians(el_deg)
    part.torus((0.0, 0.0, c.z + radii[2] * math.sin(el)), radii[0] * math.cos(el), radii[1] * math.cos(el),
               0.030, M["hat_trim"], segs=48)  # 翻边
    part.sphere((0.0, 0.0, c.z + radii[2] + 0.035), (0.055, 0.055, 0.050), M["hat_trim"])  # 绒球
    return part.finish()


def _rounded_rect(hw, hh, rad, n=4):
    pts = []
    for cx, cy, a0 in ((hw - rad, hh - rad, 0), (-hw + rad, hh - rad, 90),
                       (-hw + rad, -hh + rad, 180), (hw - rad, -hh + rad, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def build_glasses(name, style="round"):
    part = Part(name)
    centers = {}
    for sg in (1, -1):
        p, n, rot, _, _ = face_anchor(23.0 * sg, 2.0, 0.024)
        centers[sg] = p
        if style == "round":
            part.torus(p, 0.072, 0.072, 0.007, M["glasses"], rot=n.to_track_quat("Z", "Y"), segs=24, tsegs=6)
        else:  # 方框
            q = n.to_track_quat("Z", "Y")
            pts = [p + q @ Vector((x, y, 0.0)) for x, y in _rounded_rect(0.066, 0.056, 0.020)]
            part.tube(pts, 0.007, M["glasses"], segs=6, closed=True)
    mid = face_pt(0, 4, 0.008)[0]
    part.tube([centers[1] + Vector((-0.070, 0, 0.004)), mid, centers[-1] + Vector((0.070, 0, 0.004))],
              0.006, M["glasses"], segs=6)  # 鼻梁
    for sg in (1, -1):  # 镜腿
        outer = centers[sg] + Vector((sg * 0.072, 0, 0.006))
        ear = face_pt(88 * sg, 6, 0.022)[0]
        part.tube([outer, (outer + ear) / 2 + Vector((sg * 0.012, 0, 0)), ear], 0.005, M["glasses"], segs=6)
    return part.finish()


# ----------------------------------------------------------------- 注册表
def _fixed(fn, *args):
    return lambda name: fn(name, *args)


def _fixed_pair(fn, style):
    return lambda name, sg: fn(name, sg, style)


# 固定部件：(节点名, 骨骼, 部件 id, 左右, 构造函数)
BASE_PARTS = [
    ("part_head", "head", "head", None, build_head),
    ("part_ear_L", "head", "ear", "L", lambda n: build_ear(n, 1)),
    ("part_ear_R", "head", "ear", "R", lambda n: build_ear(n, -1)),
    ("part_cheek_L", "head", "cheek", "L", lambda n: build_cheek(n, 1)),
    ("part_cheek_R", "head", "cheek", "R", lambda n: build_cheek(n, -1)),
    ("part_torso", "spine", "torso", None, build_torso),
    ("part_pelvis", "hips", "pelvis", None, build_pelvis),
]
for _s, _sg in (("L", 1), ("R", -1)):
    BASE_PARTS += [
        (f"part_arm_upper_{_s}", f"upperarm_{_s}", "arm", _s, (lambda sg: lambda n: build_arm_upper(n, sg))(_sg)),
        (f"part_arm_lower_{_s}", f"forearm_{_s}", "arm", _s, (lambda sg: lambda n: build_arm_lower(n, sg))(_sg)),
        (f"part_hand_{_s}", f"hand_{_s}", "hand", _s, (lambda sg: lambda n: build_hand(n, sg))(_sg)),
        (f"part_leg_upper_{_s}", f"thigh_{_s}", "leg", _s, (lambda sg: lambda n: build_leg_upper(n, sg))(_sg)),
        (f"part_leg_lower_{_s}", f"shin_{_s}", "leg", _s, (lambda sg: lambda n: build_leg_lower(n, sg))(_sg)),
        (f"part_foot_{_s}", f"foot_{_s}", "foot", _s, (lambda sg: lambda n: build_foot(n, sg))(_sg)),
    ]

# 可替换部件：每个集合对应一个部件 id；default=None 表示默认不戴。
# paired=True 的集合左右各出一个节点（var_<集合>_<款式>_L / _R）。
# variants 的每一项可以是：函数 | (函数, 骨骼) | [(节点后缀, 函数, 骨骼), ...]（一个款式拆成多个节点时用）。
VARIANT_SETS = {
    "hair": dict(part="hair", bone="head", default="short", paired=False, variants={
        "short": build_hair_short,
        "bob": build_hair_bob,
        "ponytail": build_hair_ponytail,
        "twin_tails": build_hair_twin_tails,
        "bun": build_hair_bun,
        "long": [("", build_hair_long, "head"), ("_back", build_hair_long_back, "spine")],
    }),
    "eyes": dict(part="eye", bone="head", default="round", paired=True,
                 variants={s: _fixed_pair(build_eye, s) for s in EYES}),
    "brows": dict(part="eyebrow", bone="head", default="neutral", paired=True,
                  variants={s: _fixed_pair(build_brow, s) for s in BROWS}),
    "nose": dict(part="nose", bone="head", default="button", paired=False,
                 variants={"button": _fixed(build_nose, "button"), "round": _fixed(build_nose, "round")}),
    "mouth": dict(part="mouth", bone="head", default="smile", paired=False,
                  variants={s: _fixed(build_mouth, s) for s in MOUTHS}),
    "hat": dict(part="hat", bone="head", default=None, paired=False, variants={
        "cap": build_hat_cap,
        "beanie": build_hat_beanie,
    }),
    "glasses": dict(part="glasses", bone="head", default=None, paired=False, variants={
        "round": _fixed(build_glasses, "round"),
        "square": _fixed(build_glasses, "square"),
    }),
}

# 教学单词：部件 id → (英文, 中文)
LABELS = {
    "head": ("head", "头"),
    "hair": ("hair", "头发"),
    "eye": ("eye", "眼睛"),
    "eyebrow": ("eyebrow", "眉毛"),
    "ear": ("ear", "耳朵"),
    "nose": ("nose", "鼻子"),
    "mouth": ("mouth", "嘴巴"),
    "cheek": ("cheek", "脸颊"),
    "torso": ("shirt", "上衣"),
    "pelvis": ("shorts", "短裤"),
    "arm": ("arm", "手臂"),
    "hand": ("hand", "手"),
    "leg": ("leg", "腿"),
    "foot": ("foot", "脚"),
    "hat": ("hat", "帽子"),
    "glasses": ("glasses", "眼镜"),
}

# 预留挂点（空物体）：以后要挂 3D 文字、小饰品时直接用
SLOTS = [
    ("slot_hat", "head", (0.0, 0.0, 1.40)),
    ("slot_glasses", "head", (0.0, -0.30, 1.07)),
    ("slot_hair", "head", tuple(HEAD_C)),
    ("slot_face", "head", (0.0, -0.29, 1.03)),
]


def variant_node_name(set_name, variant, side_tag=None):
    return f"var_{set_name}_{variant}" + (f"_{side_tag}" if side_tag else "")


def _variant_entries(entry):
    """把 variants 里的一项统一成 [(节点后缀, 函数, 骨骼或 None)]。"""
    if isinstance(entry, list):
        return entry
    if isinstance(entry, tuple):
        return [("", entry[0], entry[1])]
    return [("", entry, None)]


def variant_nodes():
    """所有款式节点的完整名字（校验脚本用）。"""
    out = []
    for set_name, spec in VARIANT_SETS.items():
        for variant, entry in spec["variants"].items():
            for suffix, _fn, _bone in _variant_entries(entry):
                for side_tag in (("L", "R") if spec["paired"] else (None,)):
                    out.append(variant_node_name(set_name, variant, side_tag) + suffix)
    return out


def build_base_parts(coll):
    out = []
    for node, bone, part_id, side_tag, fn in BASE_PARTS:
        ob = fn(node)
        _move(ob, coll)
        ob["part_id"] = part_id
        if side_tag:
            ob["side"] = side_tag
        out.append((ob, dict(node=node, bone=bone, part=part_id, side=side_tag)))
    # 脖子被大头完全挡住，点不到，所以不作为部件；留一个辅助节点撑住仰头时的下巴
    ob = build_neck("aux_neck")
    _move(ob, coll)
    out.append((ob, dict(node="aux_neck", bone="spine", part=None, side=None)))
    return out


def build_variants(coll):
    out = []
    for set_name, spec in VARIANT_SETS.items():
        for variant, entry in spec["variants"].items():
            is_default = variant == spec["default"]
            for side_tag, sg in ((("L", 1), ("R", -1)) if spec["paired"] else ((None, None),)):
                for suffix, fn, bone in _variant_entries(entry):
                    node = variant_node_name(set_name, variant, side_tag) + suffix
                    ob = fn(node, sg) if spec["paired"] else fn(node)
                    _move(ob, coll)
                    ob["part_id"] = spec["part"]
                    ob["set"] = set_name
                    ob["variant"] = variant
                    ob["default_visible"] = bool(is_default)
                    if side_tag:
                        ob["side"] = side_tag
                    out.append((ob, dict(node=node, bone=bone or spec["bone"], part=spec["part"], side=side_tag,
                                         set=set_name, variant=variant, default_visible=bool(is_default))))
    return out


def build_slots(coll):
    out = []
    for node, bone, pos in SLOTS:
        ob = bpy.data.objects.new(node, None)
        ob.empty_display_type = "PLAIN_AXES"
        ob.empty_display_size = 0.03
        ob.location = Vector(pos)
        coll.objects.link(ob)
        ob["slot"] = node
        out.append((ob, dict(node=node, bone=bone, position=list(pos))))
    return out


def _move(ob, coll):
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    coll.objects.link(ob)
