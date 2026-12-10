# -*- coding: utf-8 -*-
"""char_rig —— 骨架与绑定。

每个部件是独立 mesh，用“骨骼父子”（bone parenting）挂在对应骨骼上，而不是蒙皮：
  * 点击拾取只按节点名判断，不用反查骨骼权重；
  * 换发型/帽子只是换一个挂在头骨下面的节点；
  * 导出 glTF 后就是“骨骼节点 → 子 mesh”的普通层级，three.js 里直接能点。
"""
import bpy
from mathutils import Matrix, Vector

from char_parts import JOINTS, side

RIG_NAME = "CharacterRig"


def bone_table():
    """(骨骼名, 头, 尾, 父骨骼)。左右各一套，命名与 char_parts 的骨骼引用一致。"""
    j = JOINTS
    rows = [
        ("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.12), None),
        ("hips", (0.0, 0.0, 0.41), (0.0, 0.0, 0.50), "root"),
        ("spine", (0.0, 0.0, 0.50), (0.0, 0.0, 0.77), "hips"),
        ("head", (0.0, 0.0, 0.78), (0.0, 0.0, 1.30), "spine"),
    ]
    for s, sg in (("L", 1), ("R", -1)):
        sh, el, wr = (side(j[k], sg) for k in ("shoulder", "elbow", "wrist"))
        rows += [
            (f"upperarm_{s}", sh, el, "spine"),
            (f"forearm_{s}", el, wr, f"upperarm_{s}"),
            (f"hand_{s}", wr, wr + (wr - el).normalized() * 0.08, f"forearm_{s}"),
        ]
        hp, kn, an = (side(j[k], sg) for k in ("hip", "knee", "ankle"))
        rows += [
            (f"thigh_{s}", hp, kn, "hips"),
            (f"shin_{s}", kn, an, f"thigh_{s}"),
            (f"foot_{s}", an, an + Vector((0.0, -0.12, -0.045)), f"shin_{s}"),
        ]
    return rows


def build_rig(coll):
    arm = bpy.data.armatures.new(RIG_NAME)
    ob = bpy.data.objects.new(RIG_NAME, arm)
    coll.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, tail, parent in bone_table():
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail = Vector(head), Vector(tail)
        eb.roll = 0.0
        if parent:
            eb.parent = arm.edit_bones[parent]
        eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.display_type = "OCTAHEDRAL"
    ob.show_in_front = True
    return ob


def parent_to_bone(ob, rig, bone_name):
    """把（静止姿态下已在世界坐标里的）物体挂到骨骼上，保持世界位置不变。"""
    bone = rig.data.bones[bone_name]
    ob.parent = rig
    ob.parent_type = "BONE"
    ob.parent_bone = bone_name
    pm = rig.matrix_world @ bone.matrix_local @ Matrix.Translation((0.0, bone.length, 0.0))
    ob.matrix_parent_inverse = pm.inverted()


def reset_pose(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
