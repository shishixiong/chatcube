# -*- coding: utf-8 -*-
"""char_anim —— 程序化动作（走/跑/跳/坐/躺/挥手/待机）。

动作不逐帧手调，而是用“语义参数”描述（腿前摆多少度、膝盖弯多少度……），
再换算成每根骨骼的局部旋转。语义角度以骨架静止姿态的坐标轴为基准，并随父骨骼
一起转动，所以坐着时弯膝盖、抬手时摆手肘都符合直觉。

角度符号（角色面朝 -Y，左手边 +X）：
  *_fwd   四肢从自然下垂向前摆的角度（0=下垂，90=水平向前，180=举过头顶）
  *_out   四肢向外侧展开的角度
  knee    膝盖向后弯；elbow 手肘向前弯；elbow_*_side 手肘向外侧摆
  *_pitch 躯干/头向前倾；*_yaw 向左转；*_tilt 头向左侧歪
"""
import math

import bpy
from mathutils import Euler, Vector

from char_kit import smoothstep

FPS = 24
THIGH, SHIN = 0.17, 0.165  # 大腿、小腿长度（髋→膝、膝→踝）


def leg_drop(fwd, knee):
    """腿前摆 fwd、膝盖弯 knee 时，脚相对站立高度下降了多少（用来让脚贴地）。"""
    f, k = math.radians(fwd), math.radians(knee)
    return THIGH * (1 - math.cos(f)) + SHIN * (1 - math.cos(f - k))


def foot_lift(a_deg):
    """脚掌绕踝关节转 a 度（脚尖向下为正）时，为让鞋底最低点仍贴地，踝关节要抬高多少。

    鞋底是一个半轴 0.108×0.018 的椭圆，中心在踝关节前 0.04、下 0.057 处。
    a>0 是踮脚（踝要升高），a<0 是勾脚（脚跟先着地，髋要略降）。
    """
    a = math.radians(a_deg)
    s, c = math.sin(a), math.cos(a)
    return 0.040 * s + 0.057 * c + math.sqrt((0.108 * s) ** 2 + (0.018 * c) ** 2) - 0.075


# --------------------------------------------------------------- 语义 → 通道
def semantic_to_channels(P):
    """语义参数字典 → ({骨骼: (欧拉顺序, rx, ry, rz)}, {骨骼: 位移})。"""
    rots = {}

    def S(name, rx=0.0, ry=0.0, rz=0.0, order="XYZ"):
        rots[name] = (order, rx, ry, rz)

    S("root", rx=P.get("root_pitch", 0.0), rz=P.get("root_yaw", 0.0))
    S("hips", rx=P.get("hips_pitch", 0.0), ry=P.get("hips_roll", 0.0), rz=P.get("hips_yaw", 0.0))
    S("spine", rx=P.get("spine_pitch", 0.0), ry=P.get("spine_roll", 0.0), rz=P.get("spine_yaw", 0.0))
    S("head", rx=P.get("head_pitch", 0.0), ry=P.get("head_tilt", 0.0), rz=P.get("head_yaw", 0.0))
    for s, sg in (("L", 1.0), ("R", -1.0)):
        # 四肢用 YXZ：先外展（绕 Y），再前后摆（绕 X），等于“外展角 + 前摆角”的球坐标
        S(f"upperarm_{s}", rx=-P.get(f"arm_{s}_fwd", 0.0), ry=-sg * P.get(f"arm_{s}_out", 0.0), order="YXZ")
        S(f"forearm_{s}", rx=-P.get(f"elbow_{s}", 0.0), ry=-sg * P.get(f"elbow_{s}_side", 0.0))
        S(f"hand_{s}", rx=-P.get(f"wrist_{s}", 0.0))
        S(f"thigh_{s}", rx=-P.get(f"leg_{s}_fwd", 0.0), ry=-sg * P.get(f"leg_{s}_out", 0.0), order="YXZ")
        S(f"shin_{s}", rx=P.get(f"knee_{s}", 0.0))
        S(f"foot_{s}", rx=P.get(f"foot_{s}", 0.0))
    locs = {
        "root": (0.0, 0.0, P.get("root_z", 0.0)),
        "hips": (P.get("hips_x", 0.0), P.get("hips_y", 0.0), P.get("hips_z", 0.0)),
    }
    return rots, locs


def apply_pose(rig, P, rest, prev=None):
    """把语义姿态写进 pose bones。rest: 骨骼静止旋转；prev: 上一次的四元数（保持符号连续）。"""
    rots, locs = semantic_to_channels(P)
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        order, rx, ry, rz = rots.get(pb.name, ("XYZ", 0.0, 0.0, 0.0))
        rw = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), order).to_matrix()
        rr = rest[pb.name]
        q = (rr.inverted() @ rw @ rr).to_quaternion()
        if prev is not None:
            if prev.get(pb.name) is not None and prev[pb.name].dot(q) < 0.0:
                q.negate()
            prev[pb.name] = q.copy()
        pb.rotation_quaternion = q
        loc = locs.get(pb.name)
        pb.location = (rr.inverted() @ Vector(loc)) if loc else (0.0, 0.0, 0.0)


# --------------------------------------------------------------- 关键帧工具
def _blend(a, b, s):
    return {k: a.get(k, 0.0) * (1 - s) + b.get(k, 0.0) * s for k in set(a) | set(b)}


def _keys(keys, t):
    """关键姿态之间用 smoothstep 插值。keys: [(t, {参数})]，按 t 升序。"""
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return _blend(p0, p1, smoothstep((t - t0) / (t1 - t0)))
    return dict(keys[-1][1])


def _expand(P):
    """对称参数（leg_fwd 等）展开成左右两份，键名与 semantic_to_channels 对应。"""
    Q = dict(P)
    for k, tmpl in _SYMMETRIC.items():
        if k in P:
            Q[tmpl.format(s="L")] = Q[tmpl.format(s="R")] = P[k]
    return Q


_SYMMETRIC = {
    "leg_fwd": "leg_{s}_fwd",
    "leg_out": "leg_{s}_out",
    "knee": "knee_{s}",
    "foot": "foot_{s}",
    "arm_fwd": "arm_{s}_fwd",
    "arm_out": "arm_{s}_out",
    "elbow": "elbow_{s}",
    "elbow_side": "elbow_{s}_side",
}


# --------------------------------------------------------------- 动作定义
def pose_idle(t):
    ph = math.tau * t
    return dict(spine_pitch=1.2 * math.sin(ph), head_pitch=-1.5 * math.sin(ph - 0.6),
                arm_L_out=2.0 + 1.5 * math.sin(ph), arm_R_out=2.0 + 1.5 * math.sin(ph),
                arm_L_fwd=2.0 * math.sin(ph), arm_R_fwd=-2.0 * math.sin(ph),
                elbow_L=6.0, elbow_R=6.0)


def pose_stand(t):
    """站立：比 idle 更安静，教 stand 这个词时用。"""
    ph = math.tau * t
    return dict(spine_pitch=0.8 * math.sin(ph), head_pitch=-1.0 * math.sin(ph - 0.6),
                arm_L_out=1.0, arm_R_out=1.0, elbow_L=4.0, elbow_R=4.0)


def pose_walk(t):
    ph = math.tau * t
    a = 28.0
    f_l, f_r = a * math.sin(ph), -a * math.sin(ph)
    k_l = 6.0 + 42.0 * max(0.0, math.cos(ph)) ** 1.3  # 腿向前摆的半程里屈膝
    k_r = 6.0 + 42.0 * max(0.0, -math.cos(ph)) ** 1.3
    return dict(leg_L_fwd=f_l, knee_L=k_l, foot_L=f_l - k_l,  # foot = fwd - knee：脚掌保持水平
                leg_R_fwd=f_r, knee_R=k_r, foot_R=f_r - k_r,
                hips_z=max(-leg_drop(f_l, k_l), -leg_drop(f_r, k_r)),  # 支撑腿贴地
                arm_L_fwd=-24.0 * math.sin(ph), arm_R_fwd=24.0 * math.sin(ph),
                elbow_L=14.0 + 8.0 * max(0.0, -math.sin(ph)),
                elbow_R=14.0 + 8.0 * max(0.0, math.sin(ph)),
                hips_yaw=5.0 * math.sin(ph), spine_yaw=-7.0 * math.sin(ph),
                head_yaw=2.0 * math.sin(ph), spine_pitch=3.0)


def pose_run(t):
    ph = math.tau * t
    a = 46.0
    f_l, f_r = a * math.sin(ph), -a * math.sin(ph)
    k_l = 22.0 + 70.0 * max(0.0, math.cos(ph)) ** 1.2
    k_r = 22.0 + 70.0 * max(0.0, -math.cos(ph)) ** 1.2
    return dict(leg_L_fwd=f_l, knee_L=k_l, foot_L=f_l - k_l,
                leg_R_fwd=f_r, knee_R=k_r, foot_R=f_r - k_r,
                hips_z=max(-leg_drop(f_l, k_l), -leg_drop(f_r, k_r)) + 0.055 * math.sin(ph) ** 2,  # 腾空
                arm_L_fwd=-42.0 * math.sin(ph), arm_R_fwd=42.0 * math.sin(ph),
                elbow_L=85.0, elbow_R=85.0,
                hips_yaw=8.0 * math.sin(ph), spine_yaw=-12.0 * math.sin(ph),
                head_yaw=4.0 * math.sin(ph), spine_pitch=14.0, head_pitch=-8.0)


JUMP = [
    (0.00, {}),
    (0.14, dict(leg_fwd=58, knee=110, foot=-52, spine_pitch=22, head_pitch=-10, arm_fwd=-40, arm_out=10, elbow=20)),
    (0.26, dict(leg_fwd=0, knee=0, foot=28, spine_pitch=-4, head_pitch=-4, arm_fwd=150, arm_out=35, elbow=10)),
    (0.46, dict(leg_fwd=34, knee=72, foot=-20, spine_pitch=-6, head_pitch=-6, arm_fwd=162, arm_out=35, elbow=14)),
    (0.68, dict(leg_fwd=6, knee=10, foot=-8, spine_pitch=4, arm_fwd=70, arm_out=25, elbow=20)),
    (0.80, dict(leg_fwd=50, knee=96, foot=-46, spine_pitch=18, head_pitch=-6, arm_fwd=-20, arm_out=10, elbow=25)),
    (1.00, {}),
]


def pose_jump(t):
    P = _expand(_keys(JUMP, t))
    h = 0.0
    if 0.26 < t < 0.68:  # 腾空抛物线
        s = (t - 0.26) / 0.42
        h = 4 * 0.32 * s * (1 - s)
    f, k = P.get("leg_L_fwd", 0.0), P.get("knee_L", 0.0)
    P["hips_z"] = -leg_drop(f, k) + h + foot_lift(k - f + P.get("foot_L", 0.0))  # 蹬地时踮脚
    return P


_SIT_FLOOR = dict(leg_fwd=88.6, knee=0, leg_out=8, spine_pitch=4, arm_fwd=44, arm_out=-5, elbow=5)
SIT = [
    (0.00, {}),
    (0.16, dict(leg_fwd=42, knee=40, foot=2, spine_pitch=30, head_pitch=-12, arm_fwd=55, elbow=10)),
    (0.34, _SIT_FLOOR),
    (1.00, _SIT_FLOOR),
]


def pose_sit(t):
    """坐在地上，两腿前伸。"""
    P = _expand(_keys(SIT, t))
    hold = smoothstep((t - 0.34) / 0.1)
    P["spine_pitch"] = P.get("spine_pitch", 0.0) + 1.5 * math.sin(math.tau * 2 * t) * hold
    P["head_tilt"] = 3.0 * math.sin(math.tau * t) * hold
    f, k = P.get("leg_L_fwd", 0.0), P.get("knee_L", 0.0)
    P["hips_z"] = -leg_drop(f, k) + foot_lift(k - f + P.get("foot_L", 0.0))  # 脚跟不离地
    return P


_SIT_CHAIR = dict(leg_fwd=86, knee=86, spine_pitch=2, arm_fwd=44, arm_out=-8, elbow=4)
SIT_CHAIR = [
    (0.00, {}),
    (0.16, dict(leg_fwd=50, knee=60, foot=-10, spine_pitch=26, head_pitch=-8, arm_fwd=40, elbow=20)),
    (0.34, _SIT_CHAIR),
    (1.00, _SIT_CHAIR),
]


def pose_sit_chair(t):
    """坐在椅子上（椅面高约 0.18 m），大腿水平、小腿垂直。"""
    P = _expand(_keys(SIT_CHAIR, t))
    hold = smoothstep((t - 0.34) / 0.1)
    P["spine_pitch"] = P.get("spine_pitch", 0.0) + 1.2 * math.sin(math.tau * 2 * t) * hold
    P["head_tilt"] = 2.5 * math.sin(math.tau * t) * hold
    f, k = P.get("leg_L_fwd", 0.0), P.get("knee_L", 0.0)
    P["foot_L"] = P["foot_R"] = f - k
    P["hips_z"] = -leg_drop(f, k)
    return P


_LIE = dict(root_pitch=-80.1, root_z=0.058, spine_pitch=7, arm_fwd=-15, arm_out=22, leg_out=7, elbow=8)
LIE = [
    (0.00, {}),
    (0.12, dict(leg_fwd=30, knee=60, foot=-30, spine_pitch=20, arm_fwd=-20)),
    (0.40, _LIE),
    (1.00, _LIE),
]


def pose_lie(t):
    """仰面躺下：整个身体绕脚跟向后倒，头枕在地上。"""
    P = _expand(_keys(LIE, t))
    hold = smoothstep((t - 0.40) / 0.1)
    P["spine_pitch"] = P.get("spine_pitch", 0.0) + 1.0 * math.sin(math.tau * 2 * t) * hold
    f, k = P.get("leg_L_fwd", 0.0), P.get("knee_L", 0.0)
    P["hips_z"] = -leg_drop(f, k) + foot_lift(k - f + P.get("foot_L", 0.0))
    return P


def pose_wave(t):
    ph = math.tau * t
    # 静止姿态下手臂本来就外张约 15°，所以 out 取 83° 时上臂实际离下垂方向 100°
    return dict(arm_R_out=83, elbow_R_side=43 + 20 * math.sin(2 * ph),  # 手在 120°~160° 之间摆，不会碰到头
                arm_L_out=4, head_tilt=-5, spine_roll=2.0 * math.sin(ph),
                head_yaw=-4.0, spine_pitch=-1.5)


# (名称, 帧数, 是否循环, 姿态函数, 说明)
ACTIONS = [
    ("idle", 48, True, pose_idle, "待机呼吸"),
    ("stand", 24, True, pose_stand, "站立"),
    ("walk", 24, True, pose_walk, "走路"),
    ("run", 16, True, pose_run, "跑步"),
    ("jump", 36, False, pose_jump, "原地起跳落地"),
    ("sit", 48, False, pose_sit, "坐到地上"),
    ("sit_chair", 48, False, pose_sit_chair, "坐到椅子上"),
    ("lie", 48, False, pose_lie, "仰面躺下"),
    ("wave", 32, True, pose_wave, "挥手打招呼"),
]


# --------------------------------------------------------------- 烘焙
def bake_action(rig, name, frames, pose_fn):
    """逐帧采样姿态函数，写成一条 Blender Action（24fps，从第 0 帧开始）。"""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create().action = act
    rest = {b.name: b.matrix_local.to_3x3() for b in rig.data.bones}
    prev = {}
    for f in range(frames + 1):
        apply_pose(rig, pose_fn(f / frames), rest, prev)
        for pb in rig.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=f, group=pb.name)
            if pb.name in ("root", "hips"):
                pb.keyframe_insert("location", frame=f, group=pb.name)
    return act


def bake_all(rig):
    return [bake_action(rig, name, frames, fn) for name, frames, _loop, fn, _desc in ACTIONS]


def push_to_nla(rig, actions):
    """每条 Action 放进一条同名 NLA 轨道 —— glTF 导出器据此导出成独立的动画片段。"""
    ad = rig.animation_data
    ad.action = None
    for act in actions:
        tr = ad.nla_tracks.new()
        tr.name = act.name
        st = tr.strips.new(act.name, 0, act)
        try:  # Blender 4.4+ 的分槽 Action
            if st.action_slot is None and len(act.slots):
                st.action_slot = act.slots[0]
        except AttributeError:
            pass
    return ad


def activate(rig, name):
    """预览/渲染用：把某条 Action 设为当前动作。name=None 回到静止姿态。"""
    ad = rig.animation_data
    if name is None:
        ad.action = None
        return None
    act = bpy.data.actions[name]
    ad.action = act
    try:
        if len(act.slots):
            ad.action_slot = act.slots[0]
    except AttributeError:
        pass
    return act
