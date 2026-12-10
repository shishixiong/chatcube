# -*- coding: utf-8 -*-
"""char_face —— 五官（眼睛 / 眉毛 / 鼻子 / 嘴巴）与表情预设。

一个“表情”= 眼睛 + 眉毛 + 嘴巴三个款式的组合（见 EXPRESSIONS）。
加新表情：先在 build_eye / build_brow / build_mouth 里加一个款式分支，
再在 EXPRESSIONS 里配一个组合；清单、导出、预览会自动带上。
"""
import math

from mathutils import Quaternion, Vector

from char_head import EYE_AZ, EYE_EL, M, face_anchor, face_pt
from char_kit import Part

EYES = ["round", "happy", "closed", "wide", "sad", "angry", "sleepy", "wink", "heart", "cry"]
BROWS = ["neutral", "raised", "sad", "angry", "sleepy"]
MOUTHS = ["smile", "open", "laugh", "o", "frown", "pout", "yawn"]


# ----------------------------------------------------------------- 眼睛
def _lashes(part, p, n, up, outer, k=1.0):
    for a in (25, 45, 65):  # 外眼角上方三根睫毛
        ar = math.radians(a)
        start = p + outer * (0.054 * k * math.cos(ar)) + up * (0.062 * k * math.sin(ar)) + n * 0.002
        end = start + (outer * math.cos(ar) + up * math.sin(ar)) * 0.020 * k + n * 0.006
        part.tube([start, end], 0.0035, M["lash"], segs=5)


def _round_eye(part, p, n, rot, up, outer, iris_dz=0.0):
    part.sphere(p - n * 0.006, (0.056, 0.014, 0.064), M["eye_white"], rot)  # 眼白
    part.sphere(p + n * 0.002 + up * iris_dz, (0.040, 0.010, 0.046), M["iris"], rot)  # 虹膜
    part.sphere(p + n * 0.010 + up * (0.018 + iris_dz) + Vector((0.013, 0, 0)),
                (0.013, 0.007, 0.013), M["eye_white"], rot)  # 高光
    _lashes(part, p, n, up, outer)


def _lid(part, sg, up0, tilt_deg, vr=0.030):
    """上眼睑：盖住眼睛上部的一块肤色椭圆，外加一条睫毛线。

    tilt_deg > 0 外眼角上扬（生气），< 0 外眼角下垂（难过），0 平（犯困）。
    """
    p, n, rot, out, up = face_anchor(EYE_AZ * sg, EYE_EL)
    outer = out * sg
    c = p + up * up0 - n * 0.004
    q = Quaternion(n, math.radians(tilt_deg * sg))
    part.sphere(c, (0.064, 0.016, vr), M["skin"], q @ rot)
    pts = [c + q @ (outer * (0.062 * math.cos(t)) - up * (vr * math.sin(t)) + n * 0.008)
           for t in (math.pi * i / 10 for i in range(11))]
    part.tube(pts, 0.0035, M["lash"], segs=5)


def build_eye(name, sg, style="round"):
    """sg: +1 左眼，-1 右眼。"""
    p, n, rot, out, up = face_anchor(EYE_AZ * sg, EYE_EL)
    outer = out * sg
    part = Part(name)
    if style == "wink":  # 左眼睁开、右眼笑成一道弧
        style = "round" if sg > 0 else "happy"
    if style == "round":
        _round_eye(part, p, n, rot, up, outer)
    elif style in ("happy", "closed", "cry"):  # 弯弯眼：happy ∩（笑），closed ∪（睡着/眨眼），cry ∪ + 眼泪
        sgn = 1.0 if style == "happy" else -1.0
        pts = [face_pt(EYE_AZ * sg + 8.5 * t, EYE_EL + sgn * 5.5 * (1 - t * t), 0.002)[0]
               for t in (-1 + i / 5 for i in range(11))]
        part.tube(pts, 0.008, M["lash"], segs=8)
        if style == "cry":  # 两道眼泪顺着脸颊流下来
            part.sphere(p + outer * 0.028 - up * 0.082 + n * 0.006, (0.009, 0.007, 0.030), M["tear"], rot)
            part.sphere(p - outer * 0.022 - up * 0.070 + n * 0.006, (0.007, 0.006, 0.020), M["tear"], rot)
    elif style == "wide":  # 惊讶：眼白更大、瞳孔缩小
        part.sphere(p - n * 0.005, (0.062, 0.016, 0.070), M["eye_white"], rot)
        part.sphere(p + n * 0.004, (0.027, 0.009, 0.031), M["iris"], rot)
        part.sphere(p + n * 0.011 + up * 0.012 + Vector((0.009, 0, 0)), (0.009, 0.006, 0.009), M["eye_white"], rot)
        _lashes(part, p, n, up, outer, 1.1)
    elif style == "sad":  # 难过：眼神向下、外眼角下垂、挂一滴泪
        _round_eye(part, p, n, rot, up, outer, iris_dz=-0.008)
        _lid(part, sg, 0.046, -12)
        part.sphere(p + outer * 0.050 - up * 0.052 + n * 0.006, (0.010, 0.008, 0.014), M["tear"], rot)
    elif style == "angry":  # 生气：上眼睑内低外高
        _round_eye(part, p, n, rot, up, outer)
        _lid(part, sg, 0.046, 14)
    elif style == "sleepy":  # 犯困：上眼睑盖住一半
        _round_eye(part, p, n, rot, up, outer)
        _lid(part, sg, 0.034, 0)
    elif style == "heart":  # 喜欢：爱心眼
        part.sphere(p - n * 0.006, (0.056, 0.014, 0.064), M["eye_white"], rot)
        part.heart(p + n * 0.012, 0.034, 0.012, M["heart"], rot)
        part.sphere(p + n * 0.020 + up * 0.016 + Vector((0.012, 0, 0)), (0.009, 0.006, 0.009), M["eye_white"], rot)
    return part.finish()


# ----------------------------------------------------------------- 眉毛
# 款式 → (仰角, 倾斜, 半宽, 半高)；倾斜 < 0 内侧抬起（柔和/难过），> 0 内侧压低（生气）
_BROWS = {
    "neutral": (20.5, -5.0, 0.042, 0.011),
    "raised": (25.5, -2.0, 0.040, 0.012),
    "sad": (22.0, -18.0, 0.042, 0.011),
    "angry": (18.5, 15.0, 0.044, 0.012),
    "sleepy": (18.0, -8.0, 0.040, 0.010),
}


def build_brow(name, sg, style="neutral"):
    el, tilt, w, h = _BROWS[style]
    p, n, rot, _, _ = face_anchor(EYE_AZ * sg, el)
    return Part(name).sphere(p, (w, 0.008, h), M["lash"], Quaternion(n, math.radians(tilt * sg)) @ rot).finish()


# ----------------------------------------------------------------- 鼻子 / 嘴巴
def build_nose(name, style="button"):
    p, n, rot, _, _ = face_anchor(0, -10)
    if style == "button":
        return Part(name).sphere(p + n * 0.002, (0.026, 0.022, 0.020), M["skin_shade"], rot).finish()
    return Part(name).sphere(p + n * 0.006, (0.036, 0.030, 0.032), M["nose_round"], rot).finish()


def _mouth_arc(part, half_az, el0, curve, radius):
    pts = [face_pt(half_az * t, el0 + curve * t * t, 0.003)[0] for t in (-1 + i / 6 for i in range(13))]
    part.tube(pts, radius, M["mouth"], segs=8)


def build_mouth(name, style="smile"):
    part = Part(name)
    p, n, rot, _, up = face_anchor(0, -27)
    if style == "smile":  # 微笑 ∪
        _mouth_arc(part, 9.5, -27.0, 4.0, 0.0075)
    elif style == "frown":  # 撇嘴 ∩
        _mouth_arc(part, 8.5, -28.5, -3.5, 0.0075)
    elif style == "pout":  # 生气：短而平的一横
        pts = [face_pt(5.0 * t, -29.0 - 1.0 * (1 - t * t), 0.004)[0] for t in (-1 + i / 4 for i in range(9))]
        part.tube(pts, 0.009, M["mouth"], segs=8)
    elif style == "open":  # 说话时的小口型
        part.sphere(p - n * 0.004, (0.036, 0.013, 0.026), M["mouth"], rot)
        part.sphere(p + n * 0.003 - up * 0.010, (0.022, 0.009, 0.011), M["tongue"], rot)
    elif style == "laugh":  # 大笑：露出牙齿和舌头
        part.sphere(p - n * 0.004, (0.050, 0.014, 0.036), M["mouth"], rot)
        part.sphere(p + n * 0.004 + up * 0.020, (0.040, 0.010, 0.011), M["teeth"], rot)
        part.sphere(p + n * 0.003 - up * 0.016, (0.030, 0.010, 0.014), M["tongue"], rot)
    elif style == "o":  # 惊讶的小圆嘴
        part.sphere(p - n * 0.003, (0.022, 0.012, 0.026), M["mouth"], rot)
    elif style == "yawn":  # 打哈欠
        part.sphere(p - n * 0.003, (0.027, 0.012, 0.040), M["mouth"], rot)
        part.sphere(p + n * 0.003 - up * 0.020, (0.018, 0.009, 0.012), M["tongue"], rot)
    return part.finish()


# ----------------------------------------------------------------- 表情预设
# 表情名 → 眼睛 / 眉毛 / 嘴巴款式 + (英文, 中文)
EXPRESSIONS = {
    "smile": dict(eyes="round", brows="neutral", mouth="smile", label=("smile", "微笑")),
    "happy": dict(eyes="happy", brows="raised", mouth="laugh", label=("happy", "开心")),
    "surprised": dict(eyes="wide", brows="raised", mouth="o", label=("surprised", "惊讶")),
    "sad": dict(eyes="sad", brows="sad", mouth="frown", label=("sad", "难过")),
    "angry": dict(eyes="angry", brows="angry", mouth="pout", label=("angry", "生气")),
    "sleepy": dict(eyes="sleepy", brows="sleepy", mouth="yawn", label=("sleepy", "犯困")),
    "wink": dict(eyes="wink", brows="neutral", mouth="smile", label=("wink", "眨眼")),
    "love": dict(eyes="heart", brows="raised", mouth="laugh", label=("love", "喜欢")),
    "cry": dict(eyes="cry", brows="sad", mouth="frown", label=("cry", "哭")),
}
DEFAULT_EXPRESSION = "smile"
