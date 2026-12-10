# -*- coding: utf-8 -*-
"""char_head —— 头部几何与调色板（脸、头发、帽子、眼镜共用）。

坐标约定：Z 向上，角色面朝 -Y（Blender 正面视图），角色左手边是 +X。
头部是一个略扁的椭球；五官和头发都通过 face_pt(方位角, 仰角) 贴在它的表面上。
"""
import math

from mathutils import Vector

from char_kit import face_frame, material, smoothstep

# ----------------------------------------------------------------- 调色板
PALETTE = {
    "skin": ("#FFD9B8", 0.70),
    "skin_shade": ("#F4B596", 0.70),
    "cheek": ("#FF9D9D", 0.80),
    "hair": ("#5B3A29", 0.55),
    "hair_hi": ("#96684A", 0.45),  # 发丝高光带
    "hair_tie": ("#FF6F91", 0.50),
    "eye_white": ("#FFFFFF", 0.30),
    "iris": ("#3A2618", 0.25),
    "lash": ("#4A2F20", 0.60),
    "tear": ("#8FD3FF", 0.20),
    "heart": ("#FF5C8A", 0.40),
    "teeth": ("#FFFFFF", 0.30),
    "mouth": ("#9B2C3A", 0.50),
    "tongue": ("#F58BA0", 0.50),
    "nose_round": ("#F2876F", 0.60),
    "shirt": ("#4FB3F6", 0.75),
    "shirt_trim": ("#FFFFFF", 0.75),
    "star": ("#FFD23F", 0.45),
    "shorts": ("#2F4B7C", 0.75),
    "shorts_trim": ("#4A6FB0", 0.75),
    "sock": ("#FFFFFF", 0.80),
    "shoe": ("#F25C54", 0.50),
    "sole": ("#FFFFFF", 0.60),
    "hat_red": ("#EF476F", 0.70),
    "hat_teal": ("#06D6A0", 0.80),
    "hat_trim": ("#FFFFFF", 0.80),
    "glasses": ("#2B2D42", 0.35),
    "ground": ("#E6EDF3", 0.90),
}

M = {}  # 运行时材质表：init_materials() 填充


def init_materials():
    M.clear()
    for key, (hex_color, rough) in PALETTE.items():
        M[key] = material("m_" + key, hex_color, rough)
    return M


# ----------------------------------------------------------------- 头部
HEAD_C = Vector((0.0, 0.0, 1.06))
HEAD_R = (0.307, 0.290, 0.2755)  # 椭球半轴 (x, y, z)
EYE_AZ, EYE_EL = 23.0, 2.0  # 眼睛中心的方位角（左右各一）与仰角


def wrap_deg(az):
    """弧度方位角 → (-180, 180] 度。0 = 正前方，正值转向角色左侧。"""
    return math.degrees((az + math.pi) % math.tau - math.pi)


def face_pt(az_deg, el_deg, lift=0.0):
    """头部表面一点：方位角 az、仰角 el、沿法线抬高 lift。返回 (点, 外法线)。"""
    az, el = math.radians(az_deg), math.radians(el_deg)
    d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
    p = HEAD_C + Vector((HEAD_R[0] * d.x, HEAD_R[1] * d.y, HEAD_R[2] * d.z))
    n = Vector((d.x / HEAD_R[0], d.y / HEAD_R[1], d.z / HEAD_R[2])).normalized()
    return p + n * lift, n


def face_anchor(az_deg, el_deg, lift=0.0):
    """返回 (点, 法线, 贴面旋转, 外侧切向, 上向切向)。

    贴面旋转：局部 Y 沿法线、局部 Z 朝上——扁平部件用 (宽, 厚, 高) 三个半轴即可贴脸。
    外侧切向在正面处指向 +X；另一侧的眼睛/眉毛取它的反方向。
    """
    p, n = face_pt(az_deg, el_deg, lift)
    rot, _, _ = face_frame(n)
    az, el = math.radians(az_deg), math.radians(el_deg)
    up = Vector((-math.sin(az) * math.sin(el), math.cos(az) * math.sin(el), math.cos(el)))
    up = (up - n * up.dot(n)).normalized()
    out = up.cross(n)
    return p, n, rot, out, up


def plain(front, side_el, back):
    """不分段的简单发际线（帽子用）：前 / 侧 / 后三段仰角，中间平滑过渡。返回 az(弧度) → 仰角(弧度)。"""
    f, s, b = (math.radians(v) for v in (front, side_el, back))

    def fn(az):
        d = abs(wrap_deg(az))
        if d <= 45:
            return f
        if d <= 75:
            return f + (s - f) * smoothstep((d - 45) / 30)
        if d <= 105:
            return s
        if d <= 135:
            return s + (b - s) * smoothstep((d - 105) / 30)
        return b

    return fn
