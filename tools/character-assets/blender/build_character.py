# -*- coding: utf-8 -*-
"""build_character —— 一键生成角色：character.blend + character.glb + character.json。

用法：
  * Blender MCP（在 GUI 实例里执行）：
      import sys; sys.path.insert(0, "<tools/character-assets>/blender")
      import build_character; build_character.run()
  * 命令行（后台实例）：
      blender -b --python build_character.py -- --out <目录>

流程：清空当前文件 → 部件/变体/挂点 → 骨架绑定 → 烘焙动作 → 导出 GLB → 写清单
      → 加预览灯光地面 → 保存 .blend。
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import char_anim  # noqa: E402
import char_kit  # noqa: E402
import char_parts  # noqa: E402
import char_rig  # noqa: E402

DEFAULT_OUT = os.path.join(os.path.dirname(HERE), "out")
CHAR_COLL = "Character"
PREVIEW_COLL = "Preview"


def wipe():
    """清空当前文件里的物体和数据块（保留场景和窗口布局）。"""
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials,
                 bpy.data.lights, bpy.data.cameras):
        for block in list(coll):
            coll.remove(block)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)


def new_collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def to_gltf(v):
    """Blender (x, y, z)（Z 向上）→ glTF / three.js (x, y, z)（Y 向上）。"""
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def node_bounds(ob):
    """静止姿态下的包围球（物体矩阵是单位阵，顶点即世界坐标）。"""
    pts = [v.co for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (lo + hi) / 2
    return {"center": to_gltf(c), "radius": round(max((p - c).length for p in pts), 4)}


def build_manifest(rig, base, variants, slots):
    parts = {}
    bounds = {}

    def part_entry(pid):
        if pid not in parts:
            en, zh = char_parts.LABELS[pid]
            parts[pid] = {"label": {"en": en, "zh": zh}, "default": "base", "variants": {}}
        return parts[pid]

    for ob, meta in base:
        if meta["part"] is None:
            continue
        e = part_entry(meta["part"])
        e["variants"].setdefault("base", []).append(meta["node"])
        bounds[meta["node"]] = node_bounds(ob)
    for ob, meta in variants:
        e = part_entry(meta["part"])
        e["variants"].setdefault(meta["variant"], []).append(meta["node"])
        bounds[meta["node"]] = node_bounds(ob)
        if meta["default_visible"]:
            e["default"] = meta["variant"]
    for e in parts.values():
        e["bounds"] = {n: bounds[n] for nodes in e["variants"].values() for n in nodes}

    top = max(max(v.co.z for v in ob.data.vertices) for ob, _m in base + variants)
    return {
        "name": "xiaoxing",
        "generator": "tools/character-assets/blender/build_character.py",
        "blender": bpy.app.version_string,
        "units": "m",
        "height": round(top, 3),
        "axes": {"up": "+Y", "forward": "+Z",
                 "note": "glTF/three.js 坐标；Blender 里是 Z 向上、面朝 -Y"},
        "rig": char_rig.RIG_NAME,
        "bones": [b.name for b in rig.data.bones],
        "fps": char_anim.FPS,
        "actions": [
            {"name": n, "frames": f, "duration": round(f / char_anim.FPS, 3), "loop": loop, "label": {"zh": desc}}
            for n, f, loop, _fn, desc in char_anim.ACTIONS
        ],
        "parts": parts,
        "variant_sets": {
            name: {"part": spec["part"], "default": spec["default"],
                   "variants": list(spec["variants"].keys())}
            for name, spec in char_parts.VARIANT_SETS.items()
        },
        "default_expression": char_parts.DEFAULT_EXPRESSION,
        "expressions": {
            name: {"eyes": e["eyes"], "brows": e["brows"], "mouth": e["mouth"],
                   "label": {"en": e["label"][0], "zh": e["label"][1]}}
            for name, e in char_parts.EXPRESSIONS.items()
        },
        "slots": [{"name": n, "bone": b, "position": to_gltf(Vector(p))} for n, b, p in
                  ((m["node"], m["bone"], m["position"]) for _ob, m in slots)],
        "tips": {
            "talk_mouth": "open",
            "blink": "closed",
            "seat_height": 0.18,
            "note": "variant_sets 里 default=null 的集合（帽子/眼镜）默认不显示；其余款式都要在加载后手动隐藏。",
        },
    }


def _stash(objs):
    """把物体从 Character 集合挪到临时的 Stash 集合。导出器按 collection 过滤，这样它们不会进文件。"""
    stash = bpy.data.collections.get("Stash") or bpy.data.collections.new("Stash")
    ccoll = bpy.data.collections[CHAR_COLL]
    for ob in objs:
        if ob.name in ccoll.objects:
            ccoll.objects.unlink(ob)
        if ob.name not in stash.objects:
            stash.objects.link(ob)
    return stash


def _restore(stash):
    ccoll = bpy.data.collections[CHAR_COLL]
    for ob in list(stash.objects):
        stash.objects.unlink(ob)
        ccoll.objects.link(ob)
    bpy.data.collections.remove(stash)


def export_glb(path, animations=True, frame_step=1, collection=None):
    """导出 GLB。collection 给定时只导出该集合里的物体（配合 _stash 做拆分导出）。"""
    try:
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            collection=collection or "",
            use_visible=False,          # 隐藏的非默认款式也要导出，运行时再按清单切换
            use_renderable=False,
            export_yup=True,
            export_apply=False,
            export_extras=True,         # 自定义属性 → glTF extras（three.js 的 userData）
            export_materials="EXPORT",
            export_cameras=False,
            export_lights=False,
            export_skins=True,
            export_morph=False,
            export_animations=animations,
            export_animation_mode="NLA_TRACKS",
            export_force_sampling=True,
            export_frame_range=False,
            export_frame_step=frame_step,
            export_optimize_animation_size=True,   # 丢掉恒定通道（骨骼缩放、不动的骨骼位移）
            export_rest_position_armature=True,
            export_anim_single_armature=True,
            export_reset_pose_bones=True,
        )
    finally:
        pass


def build_preview(coll):
    """预览用的地面、灯光、相机（不导出）。"""
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=1.6)
    me = bpy.data.meshes.new("preview_ground")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(char_parts.M["ground"])
    coll.objects.link(bpy.data.objects.new("preview_ground", me))
    # 主光 + 补光 + 环境光合计约等于 1.0 倍反照率：亮面不过曝，暗面也不发黑
    for name, energy, rot in (("preview_sun", 2.0, (52, 0, -32)), ("preview_fill", 0.45, (60, 0, 140))):
        li = bpy.data.lights.new(name, "SUN")
        li.energy = energy
        li.angle = math.radians(12)
        ob = bpy.data.objects.new(name, li)
        ob.rotation_euler = tuple(math.radians(a) for a in rot)
        coll.objects.link(ob)
    cam = bpy.data.cameras.new("preview_cam")
    cam.lens = 60
    coll.objects.link(bpy.data.objects.new("preview_cam", cam))
    scene = bpy.context.scene
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    ambient = nt.nodes.get("Background")
    if ambient and nt.nodes.get("Background.001") is None:
        # 环境光要弱（不然过曝），但镜头里看到的背景要亮：按“是不是相机光线”混合两个背景
        ambient.inputs[0].default_value = (0.80, 0.86, 0.93, 1.0)
        ambient.inputs[1].default_value = 0.45
        backdrop = nt.nodes.new("ShaderNodeBackground")
        backdrop.name = "Background.001"
        backdrop.inputs[0].default_value = (0.86, 0.91, 0.96, 1.0)
        backdrop.inputs[1].default_value = 1.0
        mix = nt.nodes.new("ShaderNodeMixShader")
        path = nt.nodes.new("ShaderNodeLightPath")
        out = next(n for n in nt.nodes if n.type == "OUTPUT_WORLD")
        nt.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
        nt.links.new(ambient.outputs[0], mix.inputs[1])
        nt.links.new(backdrop.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])


def run(out_dir=DEFAULT_OUT, export=True, preview=True, save=True, detail=1.0, split=False):
    """detail: 细分倍率（1.0 = 原样，0.75 约少三分之一三角形）。
    split:  True = 默认造型 + 动作导出到 character.glb，其余款式另存 character-extras.glb。"""
    os.makedirs(out_dir, exist_ok=True)
    char_kit.DETAIL = detail
    wipe()
    scene = bpy.context.scene
    scene.render.fps = char_anim.FPS
    scene.frame_start, scene.frame_end = 0, max(f for _n, f, _l, _fn, _d in char_anim.ACTIONS)

    char_parts.init_materials()
    ccoll = new_collection(CHAR_COLL)
    base = char_parts.build_base_parts(ccoll)
    variants = char_parts.build_variants(ccoll)
    slots = char_parts.build_slots(ccoll)

    rig = char_rig.build_rig(ccoll)
    bpy.context.view_layer.update()
    for ob, meta in base + variants + slots:
        char_rig.parent_to_bone(ob, rig, meta["bone"])
    for ob, meta in variants:  # 非默认款式默认隐藏（GLB 里仍然导出）
        if not meta["default_visible"]:
            ob.hide_viewport = True
            ob.hide_render = True

    actions = char_anim.bake_all(rig)
    char_anim.push_to_nla(rig, actions)
    char_rig.reset_pose(rig)
    bpy.context.view_layer.update()

    manifest = build_manifest(rig, base, variants, slots)
    glb_path = os.path.join(out_dir, "character.glb")
    extras_path = os.path.join(out_dir, "character-extras.glb")
    if export:
        if split:
            # 默认造型 + 身体 + 动作进 character.glb；其余款式进 character-extras.glb（不带骨架动画）
            extras = [ob for ob, m in variants if not m["default_visible"]]
            main_only = [ob for ob, m in base + slots] + [ob for ob, m in variants if m["default_visible"]]  # 骨架要留着做父节点
            stash = _stash(extras)
            try:
                export_glb(glb_path, animations=True, collection=CHAR_COLL)
            finally:
                _restore(stash)
            stash = _stash(main_only)
            try:
                export_glb(extras_path, animations=False, collection=CHAR_COLL)
            finally:
                _restore(stash)
            manifest["files"] = {"main": "character.glb", "extras": "character-extras.glb"}
        else:
            export_glb(glb_path)
    manifest_path = os.path.join(out_dir, "character.json")
    with open(manifest_path, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)

    if preview:
        build_preview(new_collection(PREVIEW_COLL))
    char_anim.activate(rig, "idle")
    scene.frame_set(0)

    blend_path = os.path.join(out_dir, "character.blend")
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=True)
    char_kit.DETAIL = 1.0

    tris = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, _m in base + variants)
    return {
        "blend": blend_path,
        "glb": glb_path if export else None,
        "glb_bytes": os.path.getsize(glb_path) if export and os.path.exists(glb_path) else 0,
        "extras_bytes": os.path.getsize(extras_path) if export and split else 0,
        "manifest": manifest_path,
        "objects": len(base) + len(variants) + len(slots),
        "variants": len(variants),
        "actions": [a.name for a in actions],
        "bones": len(rig.data.bones),
        "triangles": tris,
        "height": manifest["height"],
    }


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
    print("BUILD_RESULT " + json.dumps(run(out), ensure_ascii=False))
