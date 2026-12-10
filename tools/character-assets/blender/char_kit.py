# -*- coding: utf-8 -*-
"""char_kit —— 角色建模小工具箱（Blender 4.x）。

约定：
* 所有几何都直接在“世界坐标（静止姿态）”里生成，物体矩阵保持单位矩阵。
  绑定骨骼时只需算一个 parent inverse，不必在局部/世界坐标之间来回换算。
* 一个 Part = 一个 mesh = 一个可点击 / 可替换的节点。Part 把若干基本体
  攒进同一个 bmesh（多材质用 material_index 区分）。
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h, alpha=1.0):
    """#RRGGBB（sRGB）→ Blender 线性 RGBA。"""
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (_lin(r), _lin(g), _lin(b), alpha)


def material(name, hex_color, roughness=0.65, metallic=0.0):
    """按名字取或建一个纯色 Principled 材质（glTF 里就是 baseColorFactor）。"""
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    rgba = hex_rgba(hex_color)
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    m.diffuse_color = rgba  # 实体视图颜色
    m["hex"] = hex_color
    return m


def smoothstep(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3.0 - 2.0 * x)


DETAIL = 1.0  # 全局细分倍率：0.75 约少三分之一三角形，小部件仍然圆润


def _n(v, lo):
    return max(lo, int(round(v * DETAIL)))


class Part:
    """把若干基本体攒进同一个 mesh 的小 builder。"""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    # ------------------------------------------------------------------ 内部
    def _mi(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    @staticmethod
    def _xf(origin=(0.0, 0.0, 0.0), rot=None):
        m = Matrix.Translation(Vector(origin))
        if rot is not None:
            m = m @ rot.to_matrix().to_4x4()
        return m

    def _tag(self, verts, mat, smooth=True):
        mi = self._mi(mat)
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = mi
            f.smooth = smooth

    # ---------------------------------------------------------------- 基本体
    def sphere(self, center, radii, mat, rot=None, segs=16, rings=8):
        """椭球：radii 是局部 (x, y, z) 半轴，rot 把局部轴转到世界。"""
        segs, rings = _n(segs, 8), _n(rings, 5)
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=1.0)
        m = self._xf(center, rot) @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
        for v in res["verts"]:
            v.co = m @ v.co
        self._tag(res["verts"], mat)
        return self

    def lathe(self, profile, mat, segs=20, origin=(0.0, 0.0, 0.0), sx=1.0, sy=1.0,
              rot=None, closed=False, smooth=True):
        """把 (r, z) 轮廓绕局部 Z 轴旋转成体；sx/sy 压扁截面；r=0 处收成极点。"""
        segs = _n(segs, 8)
        mi = self._mi(mat)
        m = self._xf(origin, rot)
        rings = []
        for r, z in profile:
            if r < 1e-7:
                rings.append([self.bm.verts.new(m @ Vector((0.0, 0.0, z)))])
            else:
                rings.append([
                    self.bm.verts.new(m @ Vector((r * sx * math.cos(math.tau * j / segs),
                                                  r * sy * math.sin(math.tau * j / segs), z)))
                    for j in range(segs)])
        n = len(rings)
        pairs = [(i, i + 1) for i in range(n - 1)] + ([(n - 1, 0)] if closed else [])
        for a, b in pairs:
            ra, rb = rings[a], rings[b]
            if len(ra) == 1 and len(rb) == 1:
                continue
            for j in range(segs):
                k = (j + 1) % segs
                if len(ra) == 1:
                    vs = (ra[0], rb[k], rb[j])
                elif len(rb) == 1:
                    vs = (ra[j], ra[k], rb[0])
                else:
                    vs = (ra[j], ra[k], rb[k], rb[j])
                f = self.bm.faces.new(vs)
                f.material_index = mi
                f.smooth = smooth
        return self

    def capsule(self, p0, p1, r0, r1, mat, segs=16, cap=5):
        """两端半球收口的锥形胶囊（关节处自然有球头遮挡）。"""
        segs, cap = _n(segs, 8), _n(cap, 3)
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        prof = [(r0 * math.cos(a), r0 * math.sin(a))
                for a in (-math.pi / 2 + (math.pi / 2) * i / cap for i in range(cap + 1))]
        prof += [(r1 * math.cos(a), d.length + r1 * math.sin(a))
                 for a in ((math.pi / 2) * i / cap for i in range(cap + 1))]
        return self.lathe(prof, mat, segs=segs, origin=p0, rot=d.to_track_quat("Z", "Y"))

    def torus(self, center, rx, ry, r, mat, rot=None, segs=24, tsegs=8):
        """椭圆环：环半径 rx/ry（局部 XY 平面），管半径 r，局部 Z 是环轴。"""
        segs, tsegs = _n(segs, 10), _n(tsegs, 5)
        mi = self._mi(mat)
        m = self._xf(center, rot)
        rings = []
        for i in range(segs):
            th = math.tau * i / segs
            ring = []
            for j in range(tsegs):
                ph = math.tau * j / tsegs
                ring.append(self.bm.verts.new(m @ Vector((
                    (rx + r * math.cos(ph)) * math.cos(th),
                    (ry + r * math.cos(ph)) * math.sin(th),
                    r * math.sin(ph)))))
            rings.append(ring)
        for i in range(segs):
            a, b = rings[i], rings[(i + 1) % segs]
            for j in range(tsegs):
                k = (j + 1) % tsegs
                f = self.bm.faces.new((a[j], b[j], b[k], a[k]))
                f.material_index = mi
                f.smooth = True
        return self

    def tube(self, pts, radius, mat, segs=8, closed=False, radii=None, scale_n=1.0, scale_b=1.0):
        """沿折线扫掠圆截面（头发、嘴巴、镜框、镜腿都用它）。

        radii 可逐点指定粗细；scale_n / scale_b 把截面压成椭圆（沿法向 / 副法向），
        用来做“又宽又薄”的长发片。
        """
        segs = _n(segs, 4)
        mi = self._mi(mat)
        pts = [Vector(p) for p in pts]
        n = len(pts)
        radii = list(radii) if radii else [radius] * n
        tans = []
        for i in range(n):
            if closed:
                t = pts[(i + 1) % n] - pts[i - 1]
            else:
                t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            tans.append(t.normalized())
        up = Vector((0.0, 0.0, 1.0)) if abs(tans[0].z) < 0.9 else Vector((1.0, 0.0, 0.0))
        nrm = (up - tans[0] * up.dot(tans[0])).normalized()
        rings = []
        for i in range(n):
            t = tans[i]
            nrm = (nrm - t * nrm.dot(t)).normalized()  # 平行输运的简化：投影到新的法平面
            b = t.cross(nrm)
            rings.append([
                self.bm.verts.new(pts[i] + (nrm * (math.cos(math.tau * k / segs) * scale_n)
                                            + b * (math.sin(math.tau * k / segs) * scale_b)) * radii[i])
                for k in range(segs)])
        pairs = [(i, i + 1) for i in range(n - 1)] + ([(n - 1, 0)] if closed else [])
        for a, b in pairs:
            ra, rb = rings[a], rings[b]
            for j in range(segs):
                k = (j + 1) % segs
                f = self.bm.faces.new((ra[j], ra[k], rb[k], rb[j]))
                f.material_index = mi
                f.smooth = True
        if not closed:
            for end, ring, sign in ((0, rings[0], -1.0), (n - 1, rings[-1], 1.0)):
                c = self.bm.verts.new(pts[end] + tans[end] * radii[end] * 0.6 * sign * min(scale_n, scale_b))
                for j in range(segs):
                    k = (j + 1) % segs
                    tri = (c, ring[k], ring[j]) if end == 0 else (ring[j], ring[k], c)
                    f = self.bm.faces.new(tri)
                    f.material_index = mi
                    f.smooth = True
        return self

    def _flat_shape(self, center, outline, thickness, mat, rot=None):
        """把局部 XZ 平面里的一个“星形”（对原点可见）轮廓挤出成薄片，正面朝局部 -Y。"""
        mi = self._mi(mat)
        m = self._xf(center, rot)
        n = len(outline)
        front = [self.bm.verts.new(m @ Vector((x, -thickness / 2, z))) for x, z in outline]
        back = [self.bm.verts.new(m @ Vector((x, thickness / 2, z))) for x, z in outline]
        cf = self.bm.verts.new(m @ Vector((0.0, -thickness / 2, 0.0)))
        cb = self.bm.verts.new(m @ Vector((0.0, thickness / 2, 0.0)))
        faces = []
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((cf, front[j], front[i])))
            faces.append(self.bm.faces.new((cb, back[i], back[j])))
            faces.append(self.bm.faces.new((front[i], front[j], back[j], back[i])))
        for f in faces:
            f.material_index = mi
            f.smooth = False
        return self

    def star(self, center, r_out, r_in, thickness, mat, rot=None, points=5):
        """五角星徽章：位于局部 XZ 平面，正面朝局部 -Y。"""
        outline = []
        for i in range(points * 2):
            ang = math.pi / 2 + math.pi * i / points
            r = r_out if i % 2 == 0 else r_in
            outline.append((r * math.cos(ang), r * math.sin(ang)))
        return self._flat_shape(center, outline, thickness, mat, rot)

    def heart(self, center, size, thickness, mat, rot=None, n=28):
        """爱心：位于局部 XZ 平面，正面朝局部 -Y。size 是半宽。"""
        n = _n(n, 12)
        outline = []
        for i in range(n):
            t = math.tau * i / n
            x = 16 * math.sin(t) ** 3 / 17.0
            z = (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 17.0
            outline.append((x * size, (z + 0.15) * size))
        return self._flat_shape(center, outline, thickness, mat, rot)

    def dome(self, center, radii, hairline, mat, segs=64, rows=8, rim=None):
        """椭球壳：只保留 hairline(az) 以上的部分（头发、帽子）。

        az=0 是正前方（-Y），逆时针转向 +X。下缘先在 rim 椭球面上收口（默认就是壳自己），
        再向外翻出一个略低的唇边，然后沿壳面升到极点——刘海边缘因此是圆润的，而不是纸片。
        """
        segs, rows = _n(segs, 24), _n(rows, 5)
        mi = self._mi(mat)
        c = Vector(center)
        rc, rr = (Vector(rim[0]), rim[1]) if rim else (c, radii)

        def pt(az, el, cc, r):
            d = (math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))
            return self.bm.verts.new(cc + Vector((r[0] * d[0], r[1] * d[1], r[2] * d[2])))

        lip, rise = 0.012, 0.035
        cols = []
        for i in range(segs):
            az = math.tau * i / segs
            hl = hairline(az)
            col = [pt(az, hl, rc, rr), pt(az, hl - lip, c, radii), pt(az, hl + rise, c, radii)]
            for j in range(1, rows):
                col.append(pt(az, hl + rise + (math.pi / 2 - hl - rise) * j / rows, c, radii))
            cols.append(col)
        pole = self.bm.verts.new(c + Vector((0.0, 0.0, radii[2])))
        top = len(cols[0]) - 1
        for i in range(segs):
            a, b = cols[i], cols[(i + 1) % segs]
            for j in range(top):
                f = self.bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
                f.material_index = mi
                f.smooth = True
            f = self.bm.faces.new((a[top], b[top], pole))
            f.material_index = mi
            f.smooth = True
        return self

    # ------------------------------------------------------------------ 输出
    def finish(self, collection=None):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        (collection or bpy.context.scene.collection).objects.link(ob)
        return ob


def face_frame(n):
    """给定外法线，返回 (rot, 切向, 上向)：局部 Y 沿法线，局部 Z 尽量朝上。"""
    q = n.to_track_quat("Y", "Z")
    return q, q @ Vector((1.0, 0.0, 0.0)), q @ Vector((0.0, 0.0, 1.0))
