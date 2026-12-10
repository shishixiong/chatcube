# -*- coding: utf-8 -*-
"""verify_character —— 在 Blender 里对构建结果做数值体检（不依赖肉眼看图）。

    blender -b <out>/character.blend --python verify_character.py

检查：命名/父子/默认可见性、动作轨道、五官是否贴在头上、每个动作是否穿地、
关键姿态高度是否合理，最后打印正面/侧面的字符剪影。任何一项失败则以非零退出。
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import char_anim  # noqa: E402
import char_parts  # noqa: E402
import char_rig  # noqa: E402

FAILS = []


def check(ok, msg):
    print(("  ok   " if ok else "  FAIL ") + msg)
    if not ok:
        FAILS.append(msg)


def world_verts(ob):
    """返回 (n,3) 的世界坐标顶点数组。"""
    me = ob.data
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(ob.matrix_world)
    return co @ mw[:3, :3].T + mw[:3, 3]


def char_objects():
    return [o for o in bpy.data.objects if o.name.startswith(("part_", "var_", "slot_"))]


def to_rest(rig):
    """关掉动画、把骨骼摆回静止姿态。"""
    char_anim.activate(rig, None)
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    char_rig.reset_pose(rig)
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()


def visible_default():
    return [o for o in char_objects() if o.type == "MESH" and not o.hide_render]


# ------------------------------------------------------------------ 结构
def check_structure():
    print("[结构]")
    rig = bpy.data.objects[char_rig.RIG_NAME]
    objs = char_objects()
    base = [o for o in objs if o.name.startswith("part_")]
    var = [o for o in objs if o.name.startswith("var_")]
    slots = [o for o in objs if o.name.startswith("slot_")]
    check(len(base) == len(char_parts.BASE_PARTS), f"基础部件 {len(base)} 个（应为 {len(char_parts.BASE_PARTS)}）")
    expect_var = char_parts.variant_nodes()
    missing = sorted(set(expect_var) - {o.name for o in var})
    extra = sorted({o.name for o in var} - set(expect_var))
    check(not missing and not extra, f"可替换节点 {len(var)} 个（应为 {len(expect_var)}）{missing + extra or ''}")
    check(len(slots) == len(char_parts.SLOTS), f"挂点 {len(slots)} 个")
    check(all(o.parent == rig and o.parent_type == "BONE" and o.parent_bone for o in objs),
          "所有节点都挂在骨骼上")
    bad = [o.name for o in objs if not all(c.isalnum() or c == "_" for c in o.name)]
    check(not bad, f"节点名只含字母数字下划线 {bad or ''}")
    for sname, spec in char_parts.VARIANT_SETS.items():
        for vname in spec["variants"]:
            nodes = [o for o in var if o.get("set") == sname and o.get("variant") == vname]
            want_vis = vname == spec["default"]
            check(bool(nodes) and all((not o.hide_render) == want_vis for o in nodes),
                  f"款式 {sname}/{vname}: {len(nodes)} 节点，默认{'显示' if want_vis else '隐藏'}")
    bad_expr = []
    for ename, e in char_parts.EXPRESSIONS.items():
        for sname in ("eyes", "brows", "mouth"):
            if e[sname] not in char_parts.VARIANT_SETS[sname]["variants"]:
                bad_expr.append(f"{ename}.{sname}={e[sname]}")
    check(not bad_expr, f"表情预设 {len(char_parts.EXPRESSIONS)} 个引用的款式都存在 {bad_expr or ''}")
    tracks = {t.name: t for t in rig.animation_data.nla_tracks}
    check(sorted(tracks) == sorted(a[0] for a in char_anim.ACTIONS), f"NLA 轨道 {sorted(tracks)}")
    for name, frames, _loop, _fn, _d in char_anim.ACTIONS:
        act = bpy.data.actions[name]
        check(abs(act.frame_range[1] - act.frame_range[0] - frames) < 0.5,
              f"动作 {name}: {act.frame_range[0]:.0f}~{act.frame_range[1]:.0f} 帧")
    return rig


# ------------------------------------------------------------------ 静止姿态
def check_rest(rig):
    print("[静止姿态]")
    to_rest(rig)
    objs = visible_default()
    off = [o.name for o in objs if (o.matrix_world - o.matrix_world.Identity(4)).to_3x3().median_scale > 1e-5
           or o.matrix_world.translation.length > 1e-5]
    check(not off, f"静止姿态下部件矩阵都是单位阵 {off or ''}")
    zmin = min(world_verts(o)[:, 2].min() for o in objs)
    zmax = max(world_verts(o)[:, 2].max() for o in objs)
    check(abs(zmin) < 0.005, f"脚底贴地 z_min={zmin:.4f}")
    check(1.30 < zmax < 1.55, f"总高 {zmax:.3f} m（含呆毛）")
    # 五官相对头部椭球的归一化半径 e：e=1 正好在头面上。所有款式都查，不只是默认款。
    hc = np.array(char_parts.HEAD_C)
    hr = np.array(char_parts.HEAD_R)
    bad = []
    for o in char_objects():
        pid = o.get("part_id")
        if o.type != "MESH" or pid not in ("eye", "eyebrow", "ear", "nose", "mouth", "cheek", "hair"):
            continue
        if o.name == "var_hair_long_back":  # 垂在背后，离头很远
            continue
        v = world_verts(o)
        e = np.sqrt((((v - hc) / hr) ** 2).sum(axis=1))
        ok = e.max() > 1.004 and e.min() > 0.90 and e.max() < (1.70 if pid == "hair" else 1.30)
        if not ok:
            bad.append(f"{o.name} e∈[{e.min():.3f}, {e.max():.3f}]")
        if o.get("variant") in (None, char_parts.VARIANT_SETS.get(o.get("set"), {}).get("default")):
            check(ok, f"{o.name:22s} e∈[{e.min():.3f}, {e.max():.3f}]（>1 才露在头面外）")
    check(not bad, f"全部 {sum(1 for o in char_objects() if o.get('part_id') in ('eye', 'eyebrow', 'nose', 'mouth'))} 个五官款式节点都露在头面外 {bad or ''}")
    return zmax


def check_hairstyles(rig):
    """每个发型在站立 / 坐 / 躺时都不穿地。"""
    print("[发型]")
    scene = bpy.context.scene
    hair = [o for o in bpy.data.objects if o.get("set") == "hair"]
    names = sorted({o["variant"] for o in hair})
    for name in names:
        for o in hair:
            on = o["variant"] == name
            o.hide_render = not on
        lows = []
        for action, frame in ((None, 0), ("sit", 48), ("lie", 48)):
            if action:
                char_anim.activate(rig, action)
            else:
                char_anim.activate(rig, None)
                char_rig.reset_pose(rig)
            scene.frame_set(frame)
            bpy.context.view_layer.update()
            lows.append(min(world_verts(o)[:, 2].min() for o in visible_default()))
        check(min(lows) > -0.06, f"hair/{name:10s} 站立/坐/躺最低点 z={lows[0]:+.3f}/{lows[1]:+.3f}/{lows[2]:+.3f}")
    for o in hair:  # 恢复默认
        o.hide_render = o["variant"] != char_parts.VARIANT_SETS["hair"]["default"]


# ------------------------------------------------------------------ 动作
def check_actions(rig):
    print("[动作]")
    scene = bpy.context.scene
    head = bpy.data.objects["part_head"]
    pelvis = bpy.data.objects["part_pelvis"]
    foot = {s: bpy.data.objects[f"part_foot_{s}"] for s in "LR"}
    hand = {s: bpy.data.objects[f"part_hand_{s}"] for s in "LR"}
    report = {}
    for name, frames, _loop, _fn, _d in char_anim.ACTIONS:
        char_anim.activate(rig, name)
        worst, head_z, hips_z, pelvis_min, stance = [], [], [], [], []
        for f in range(0, frames + 1, max(1, frames // 24)):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            vis = visible_default()
            zmin = min(world_verts(o)[:, 2].min() for o in vis)
            worst.append((zmin, f))
            head_z.append(head.matrix_world @ Vector(char_parts.HEAD_C))
            hips_z.append(rig.pose.bones["hips"].matrix.translation.z)
            pelvis_min.append(world_verts(pelvis)[:, 2].min())
            stance.append(min(world_verts(foot[s])[:, 2].min() for s in "LR"))
        low = min(worst)
        check(low[0] > -0.02, f"{name:9s} 最低点 z={low[0]:+.3f}（第 {low[1]} 帧），无穿地")
        report[name] = dict(min_z=low[0], head_z=[round(h.z, 3) for h in head_z],
                            hips_z=[round(z, 3) for z in hips_z], pelvis_min=round(min(pelvis_min), 3),
                            stance_min=round(min(stance), 3), stance_max=round(max(stance), 3))
        if name in ("walk", "run"):
            check(-0.005 < min(stance) < 0.02 and max(stance) < 0.12,
                  f"{name:9s} 支撑脚高度 {min(stance):.3f}~{max(stance):.3f}")
        if name == "sit":
            check(abs(pelvis_min[-1]) < 0.015, f"{name:9s} 臀部落地 z={pelvis_min[-1]:.3f}")
        if name == "sit_chair":
            check(0.15 < pelvis_min[-1] < 0.21, f"{name:9s} 椅面高度 {pelvis_min[-1]:.3f}")
        if name == "lie":
            check(abs(head_z[-1].z - 0.30) < 0.04, f"{name:9s} 头心高度 {head_z[-1].z:.3f}")
        if name == "jump":
            check(max(hips_z) > 0.55, f"{name:9s} 最高髋部 z={max(hips_z):.3f}")
        if name == "wave":
            scene.frame_set(frames // 4)
            bpy.context.view_layer.update()
            hv = world_verts(hand["R"])
            hc = np.array(char_parts.HEAD_C)
            hd = np.array(head.matrix_world @ Vector(char_parts.HEAD_C))
            e = np.sqrt((((hv - hd) / np.array(char_parts.HEAD_R)) ** 2).sum(axis=1)).min()
            check(e > 1.0, f"{name:9s} 挥手时手不碰头（最小归一化距离 {e:.3f}）")
    return report


# ------------------------------------------------------------------ 字符剪影
GLYPH = {"head": "H", "hair": "*", "eye": "E", "eyebrow": "b", "ear": "a", "nose": "n", "mouth": "m",
         "cheek": "c", "neck": "k", "torso": "T", "pelvis": "P", "arm": "A", "hand": "d", "leg": "L",
         "foot": "F", "hat": "^", "glasses": "G"}


def silhouette(objs, plane, cols=84, rows=44):
    """把可见部件采样投影成字符画；plane='front' 取 x/z、'side' 取 y/z。"""
    lo, hi = (-0.48, 1.52) if plane == "front" else (-0.42, 1.52)
    if plane == "side":
        lo, hi = -0.52, 0.52
    z0, z1 = -0.03, 1.52
    depth = np.full((rows, cols), np.inf if plane == "front" else -np.inf)
    grid = np.full((rows, cols), " ", dtype="<U1")
    for o in objs:
        g = GLYPH.get(o.get("part_id"), "?")
        me = o.data
        co = world_verts(o)
        pts = [co]
        for p in me.polygons:  # 在每个面上多采些点，剪影才连续
            idx = list(p.vertices)
            a, b, c = co[idx[0]], co[idx[1]], co[idx[2]]
            for u, v in ((0.33, 0.33), (0.1, 0.1), (0.8, 0.1), (0.1, 0.8), (0.45, 0.45), (0.6, 0.2), (0.2, 0.6)):
                pts.append((a * (1 - u - v) + b * u + c * v)[None, :])
        pts = np.concatenate(pts)
        h = pts[:, 0] if plane == "front" else pts[:, 1]
        d = pts[:, 1] if plane == "front" else pts[:, 0]
        ci = ((h - lo) / (hi - lo) * cols).astype(int)
        ri = ((z1 - pts[:, 2]) / (z1 - z0) * rows).astype(int)
        ok = (ci >= 0) & (ci < cols) & (ri >= 0) & (ri < rows)
        for c, r, dd in zip(ci[ok], ri[ok], d[ok]):
            nearer = dd < depth[r, c] if plane == "front" else dd > depth[r, c]
            if nearer:
                depth[r, c] = dd
                grid[r, c] = g
    return "\n".join("".join(row) for row in grid)


def main():
    rig = check_structure()
    zmax = check_rest(rig)
    check_hairstyles(rig)
    report = check_actions(rig)
    to_rest(rig)
    print("[剪影] 正面（观察者视角，左=角色右手边）")
    print(silhouette(visible_default(), "front"))
    print("[剪影] 侧面（从角色左侧看，面朝左）")
    print(silhouette(visible_default(), "side"))
    out = os.path.join(os.path.dirname(bpy.data.filepath), "verify_report.json")
    with open(out, "w", encoding="utf-8") as fh:
        json.dump({"height": zmax, "actions": report, "fails": FAILS}, fh, ensure_ascii=False, indent=2)
    print(f"[结果] {'全部通过' if not FAILS else str(len(FAILS)) + ' 项失败'}；报告 {out}")
    if FAILS:
        sys.exit(1)


main()
