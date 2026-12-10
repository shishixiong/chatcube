# -*- coding: utf-8 -*-
"""render_previews —— 用 EEVEE 渲染角色预览图（静止姿态、动作关键帧、换装组合）。

在 MCP 的 GUI 实例里执行（后台实例没有 GPU 上下文时 EEVEE 渲染会失败）：
    import sys; sys.path.insert(0, "<tools/character-assets>/blender")
    import render_previews; render_previews.render(["rest_34", "face"])
"""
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

DEFAULT_OUT = os.path.join(os.path.dirname(HERE), "out", "preview")
STAND = (0.0, 0.0, 0.73)
PORTRAIT = (800, 1000)

# (名字, 动作, 帧, 目标点, 方位角, 仰角, 距离, 分辨率, 换装组合)
SHOTS = [
    ("rest_front", None, 0, STAND, 0, 4, 3.3, PORTRAIT, {}),
    ("rest_34", None, 0, STAND, 35, 10, 3.3, PORTRAIT, {}),
    ("rest_side", None, 0, STAND, 90, 4, 3.3, PORTRAIT, {}),
    ("rest_back", None, 0, STAND, 180, 6, 3.3, PORTRAIT, {}),
    ("face", None, 0, (0.0, 0.0, 1.05), 20, 3, 1.45, (900, 900), {}),
    ("walk", "walk", 6, STAND, 60, 8, 3.3, PORTRAIT, {}),
    ("run", "run", 4, STAND, 60, 8, 3.3, PORTRAIT, {}),
    ("jump", "jump", 17, (0.0, 0.0, 0.95), 40, 6, 3.6, PORTRAIT, {}),
    ("sit", "sit", 44, (0.0, -0.12, 0.5), 55, 12, 3.0, PORTRAIT, {}),
    ("sit_chair", "sit_chair", 44, (0.0, -0.05, 0.6), 55, 10, 3.0, PORTRAIT, {}),
    ("lie", "lie", 44, (0.0, 0.55, 0.2), 62, 24, 3.3, (1000, 620), {}),
    ("wave", "wave", 8, STAND, 20, 6, 3.3, PORTRAIT, {}),
    ("combo_a", None, 0, STAND, 30, 8, 3.3, PORTRAIT, {"hair": "bob", "hat": "cap", "glasses": "round"}),
    ("combo_b", None, 0, STAND, 30, 8, 3.3, PORTRAIT,
     {"hair": "ponytail", "hat": "beanie", "eyes": "happy", "mouth": "open"}),
    ("combo_c", None, 0, STAND, 30, 8, 3.3, PORTRAIT,
     {"hair": "short", "glasses": "square", "eyes": "closed", "mouth": "o", "nose": "round"}),
]
SHEET = ["walk", "run", "jump", "sit", "sit_chair", "lie", "wave", "rest_34"]
HAIR_STYLES = list(char_parts.VARIANT_SETS["hair"]["variants"].keys())
EXPR_NAMES = list(char_parts.EXPRESSIONS.keys())
# 每个发型一张半身照、每个表情一张脸部特写，供拼成总览
for _h in HAIR_STYLES:
    SHOTS.append((f"hair_{_h}", None, 0, (0.0, 0.0, 1.02), 24, 6, 2.05, (640, 720), {"hair": _h}))
for _e in EXPR_NAMES:
    _x = char_parts.EXPRESSIONS[_e]
    SHOTS.append((f"expr_{_e}", None, 0, (0.0, 0.0, 1.05), 10, 2, 1.30, (640, 640),
                  {"eyes": _x["eyes"], "brows": _x["brows"], "mouth": _x["mouth"]}))


def aim(cam, target, az_deg, el_deg, dist):
    az, el = math.radians(az_deg), math.radians(el_deg)
    t = Vector(target)
    eye = t + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist
    cam.location = eye
    cam.rotation_euler = (t - eye).to_track_quat("-Z", "Y").to_euler()


def dress(combo):
    """按换装组合显示款式节点；未指定的集合用默认款式。"""
    for ob in bpy.data.objects:
        if "set" not in ob.keys():
            continue
        s, v = ob["set"], ob["variant"]
        on = v == combo.get(s, char_parts.VARIANT_SETS[s]["default"])
        ob.hide_render = not on
        ob.hide_viewport = not on


def render(names=None, out_dir=DEFAULT_OUT):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    rig = bpy.data.objects[char_rig.RIG_NAME]
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    cam = bpy.data.objects["preview_cam"]
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 36
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 24
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"  # 卡通配色不要 AgX 的去饱和
    done = []
    for name, action, frame, target, az, el, dist, res, combo in SHOTS:
        if names and name not in names:
            continue
        if action:
            char_anim.activate(rig, action)
        else:
            char_anim.activate(rig, None)
            char_rig.reset_pose(rig)
        dress(combo)
        scene.frame_set(frame)
        aim(cam, target, az, el, dist)
        scene.render.resolution_x, scene.render.resolution_y = res
        scene.render.resolution_percentage = 100
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        done.append(scene.render.filepath)
    return done


def contact_sheet(names=SHEET, out_dir=DEFAULT_OUT, cols=4, cell=(400, 500), out_name="sheet.png"):
    """把若干预览图拼成一张总览（每格等比缩放后居中）。"""
    cw, ch = cell
    rows = (len(names) + cols - 1) // cols
    sheet = np.ones((rows * ch, cols * cw, 4), dtype=np.float32)
    for i, name in enumerate(names):
        path = os.path.join(out_dir, name + ".png")
        if not os.path.exists(path):
            continue
        img = bpy.data.images.load(path)
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        bpy.data.images.remove(img)
        f = min(cw / w, ch / h)
        nw, nh = max(1, int(w * f)), max(1, int(h * f))
        ys = (np.arange(nh) * h / nh).astype(int)
        xs = (np.arange(nw) * w / nw).astype(int)
        small = px[ys][:, xs]
        r, c = divmod(i, cols)
        y0 = (rows - 1 - r) * ch + (ch - nh) // 2  # 像素行自下而上
        x0 = c * cw + (cw - nw) // 2
        sheet[y0:y0 + nh, x0:x0 + nw] = small
    out = bpy.data.images.new("contact_sheet", cols * cw, rows * ch, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = os.path.join(out_dir, out_name)
    out.file_format = "PNG"
    out.save()
    return out.filepath_raw


def hair_sheet(out_dir=DEFAULT_OUT):
    return contact_sheet([f"hair_{h}" for h in HAIR_STYLES], out_dir, cols=3, cell=(400, 450), out_name="hair_sheet.png")


def expression_sheet(out_dir=DEFAULT_OUT):
    return contact_sheet([f"expr_{e}" for e in EXPR_NAMES], out_dir, cols=4, cell=(320, 320),
                         out_name="expression_sheet.png")
