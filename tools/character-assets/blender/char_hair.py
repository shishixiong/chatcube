# -*- coding: utf-8 -*-
"""char_hair —— 发型。

刘海不是一块块贴上去的“肉瘤”，而是把发际线函数做成带发尖的曲线（斜刘海 / 齐刘海 / 中分），
由 char_kit.Part.dome 一次成型；高光带、鬓角、呆毛、马尾、丸子、脑后长发是另外加的小件。

加一个发型：写 build_xxx(name)，在 char_parts.VARIANT_SETS["hair"]["variants"] 里登记。
"""
import math

from mathutils import Vector

from char_head import HEAD_C, HEAD_R, M, face_anchor, face_pt, wrap_deg
from char_kit import Part, smoothstep


# ----------------------------------------------------------------- 发际线
def _side_back(side_el, back_el):
    s, b = math.radians(side_el), math.radians(back_el)

    def fn(d):  # d = |方位角|（度）
        if d <= 105:
            return s
        if d <= 135:
            return s + (b - s) * smoothstep((d - 105) / 30)
        return b

    return fn


def fringe(base, notch=0.0, period=18.4, az0=0.0, slope=0.0, rise=None,
           edge=44.0, blend=26.0, side=-4.0, back=-36.0):
    """发际线（弧度）= 刘海曲线与两侧/后脑曲线的平滑拼接。返回 az(弧度) → 仰角(弧度)。

    base    刘海发尖的仰角（度），要略高于眉毛
    notch   发尖之间的缺口抬起多高（度）；0 = 平直
    period  相邻发尖的方位角间距（度）；az0 第一个发尖的方位角
    slope   斜刘海：每往角色左侧 1° 抬高多少度（0 = 齐刘海）
    rise    中分：正中比两侧高多少度（给定时忽略 notch / period / slope）
    edge    刘海覆盖 ±edge 范围，之后在 blend 度内过渡到两侧
    side / back  两侧、后脑的发际线仰角
    """
    sb = _side_back(side, back)

    def front(a):
        if rise is not None:
            return base + rise * (1 - min(1.0, abs(a) / edge)) ** 0.8
        x = max(-edge, min(edge, a))
        return base + slope * (x + edge) + notch * abs(math.sin(math.pi * (a - az0) / period))

    def fn(az):
        a = wrap_deg(az)
        w = 1.0 - smoothstep((abs(a) - edge) / blend)
        if w <= 0.0:
            return sb(abs(a))
        return math.radians(front(a) * w + math.degrees(sb(abs(a))) * (1 - w))

    return fn


# ----------------------------------------------------------------- 小件
def _shell(sx=1.08, sy=1.08, sz=1.13, lift=0.010):
    """发壳：比头略大一圈，顶部再高一点，显得蓬松。"""
    return HEAD_C + Vector((0.0, 0.0, lift)), (HEAD_R[0] * sx, HEAD_R[1] * sy, HEAD_R[2] * sz)


def _surface(c, radii, az_deg, el_deg, k=1.0):
    az, el = math.radians(az_deg), math.radians(el_deg)
    return c + Vector((radii[0] * math.sin(az) * math.cos(el),
                       -radii[1] * math.cos(az) * math.cos(el),
                       radii[2] * math.sin(el))) * k


def _dome(part, hl, **shell):
    c, radii = _shell(**shell)
    part.dome(c, radii, hl, M["hair"], segs=96, rows=9, rim=(HEAD_C, HEAD_R))
    return c, radii


def _highlight(part, c, radii, el=60.0, a0=-74.0, a1=74.0, r=0.012):
    """天使环：头顶前方一条浅色高光带，两端收尖。"""
    n = 24
    pts = [_surface(c, radii, a0 + (a1 - a0) * i / n, el, 1.012) for i in range(n + 1)]
    part.tube(pts, r, M["hair_hi"], segs=6, radii=[r * (0.3 + 0.7 * math.sin(math.pi * i / n)) for i in range(n + 1)])


def _side_locks(part, top=34.0, bottom=-14.0, az=60.0, lift=0.020, r=0.022):
    """鬓角：耳朵前方垂下的一绺。"""
    for sg in (1, -1):
        pts = [face_pt(az * sg, top + (bottom - top) * i / 4, lift)[0] for i in range(5)]
        part.tube(pts, r, M["hair"], segs=8, radii=[r, r * 0.95, r * 0.8, r * 0.55, r * 0.15])


def _ahoge(part, c, radii):
    """呆毛：头顶翘起的一小撮。"""
    top = c.z + radii[2]
    pts = [(0, 0, top - 0.012), (0.010, 0, top + 0.040), (0.040, -0.008, top + 0.075), (0.080, -0.016, top + 0.080)]
    part.tube(pts, 0.014, M["hair"], segs=8, radii=[0.014, 0.013, 0.009, 0.003])


def _tail(part, sg, az=90.0, el=28.0, drop=0.22):
    """侧边马尾：扎在耳朵上方，发尾不低于肩膀，免得举手时打到。"""
    base = face_pt(az * sg, el, 0.01)[0]
    pts = [base, base + Vector((sg * 0.07, 0.0, 0.01)), base + Vector((sg * 0.12, 0.0, -0.06)),
           base + Vector((sg * 0.135, 0.0, -0.15)), base + Vector((sg * 0.125, 0.0, -drop))]
    part.tube(pts, 0.05, M["hair"], segs=10, radii=[0.040, 0.055, 0.058, 0.045, 0.012])
    d = (pts[1] - pts[0]).normalized()
    part.torus(pts[0] + d * 0.02, 0.045, 0.045, 0.016, M["hair_tie"], rot=d.to_track_quat("Z", "Y"), segs=16)


# ----------------------------------------------------------------- 发型
_SWEEP = dict(base=28.5, notch=3.5, period=18.4, az0=-42.0, slope=0.18, edge=42.0, blend=30.0)
_STRAIGHT = dict(base=28.5, notch=3.0, period=18.4, az0=-46.0, edge=46.0, blend=25.0)


def build_hair_short(name):
    """斜刘海短发：发尖从角色左侧斜扫到右侧，配鬓角和呆毛。"""
    part = Part(name)
    c, radii = _dome(part, fringe(**_SWEEP))
    _highlight(part, c, radii)
    _side_locks(part)
    _ahoge(part, c, radii)
    return part.finish()


def build_hair_bob(name):
    """齐刘海波波头：两侧和后脑一直盖到下巴，发尾内扣。"""
    part = Part(name)
    c, radii = _dome(part, fringe(base=28.5, notch=3.0, period=18.4, az0=-46.0, edge=46.0, blend=25.0,
                                  side=-34.0, back=-48.0), sx=1.09, sy=1.09, sz=1.12, lift=0.008)
    _highlight(part, c, radii)
    for az in range(-150, 151, 30):
        if abs(az) < 55:
            continue
        p, n, rot, _, _ = face_anchor(az, -38 if abs(az) < 120 else -44, 0.018)
        part.sphere(p, (0.062, 0.032, 0.046), M["hair"], rot)
    return part.finish()


def build_hair_ponytail(name):
    """斜刘海 + 左侧单马尾。"""
    part = Part(name)
    c, radii = _dome(part, fringe(**_SWEEP))
    _highlight(part, c, radii)
    _side_locks(part)
    _tail(part, 1)
    return part.finish()


def build_hair_twin_tails(name):
    """齐刘海 + 双马尾。"""
    part = Part(name)
    c, radii = _dome(part, fringe(**_STRAIGHT))
    _highlight(part, c, radii)
    _tail(part, 1)
    _tail(part, -1)
    return part.finish()


def build_hair_bun(name):
    """斜刘海 + 头顶丸子。"""
    part = Part(name)
    c, radii = _dome(part, fringe(**_SWEEP))
    _highlight(part, c, radii)
    _side_locks(part)
    top = c.z + radii[2]
    part.sphere((0.0, 0.07, top + 0.045), (0.085, 0.085, 0.078), M["hair"])
    axis = Vector((0.0, 0.5, 0.85)).normalized()
    part.torus((0.0, 0.045, top + 0.004), 0.062, 0.062, 0.014, M["hair_tie"], rot=axis.to_track_quat("Z", "Y"), segs=18)
    return part.finish()


def build_hair_long(name):
    """中分长直发（头骨上的部分）：中分刘海 + 长鬓角。"""
    part = Part(name)
    c, radii = _dome(part, fringe(base=28.5, rise=13.0, edge=44.0, blend=26.0, side=-8.0, back=-40.0))
    _highlight(part, c, radii)
    _side_locks(part, bottom=-30.0, r=0.026)
    return part.finish()


def build_hair_long_back(name):
    """中分长直发（脊柱上的部分）：垂在背后的长发片。

    挂在躯干而不是头上，这样低头、转头时头发不会穿进后背。
    """
    part = Part(name)
    pts = [(0, 0.255, 0.99), (0, 0.215, 0.88), (0, 0.185, 0.76), (0, 0.172, 0.64), (0, 0.165, 0.54), (0, 0.160, 0.47)]
    part.tube(pts, 1.0, M["hair"], segs=14, radii=[0.80, 1.0, 1.05, 1.0, 0.85, 0.4],
              scale_n=0.185, scale_b=0.030)
    return part.finish()
