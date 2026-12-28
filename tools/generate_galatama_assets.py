#!/usr/bin/env python3
"""
Blender 4.3 Headless 3D Asset Generator for GALATAMA INDONESIA ONLINE.
Generates authentic, mobile-optimized glTF 2.0 (.glb) 3D models & 17 skeletal animations:
  1. angler_humanoid.glb        - Rigged Indonesian adult angler (19 bones, 17 NLA animations, cap & caping)
  2. fishing_rod_spinning.glb   - 5-bone flexible carbon rod, 6 ceramic guides, spinning reel
  3. bobber_galatama.glb        - Slender balsa & fluorescent tip Galatama pelampung
  4. landing_net_hand.glb       - Handheld aluminum/mesh serokan ikan
  5. lapak_station.glb          - Concrete platform, zinc shelter roof, plastic chair, bucket, bait bowl, rod holder, tackle bag, net
  6. umbrella_lapak.glb         - Striped Galatama sun umbrella
  7. warung_kopi.glb            - Indonesian Warung Kopi & Mie stall with sachet strings, thermos, jars & bench
  8. saung_bambu.glb            - Traditional Sundanese bamboo gazebo (Saung Kolam)
  9. tropical_coconut_palm.glb  - Curved ringed coconut palm with arched fronds & coconuts
 10. tropical_banana_cluster.glb- Lush multi-leaf Indonesian banana plant cluster
 11. toren_air.glb              - Iconic orange Indonesian water tank on steel tower
 12. aerator_kincir.glb         - Floating pond paddlewheel aerator (kincir air empang)
 13. galatama_banner.glb        - Bamboo-framed Galatama tournament spanduk banner

Coordinate convention:
  Models face -Y in Blender (+Z up), which exports to +Z forward (+Y up) in Godot 4 glTF 2.0.
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(ROOT_DIR, "client", "assets", "models")
TEX_DIR = os.path.join(ROOT_DIR, "client", "assets", "textures")
ART_SRC_DIR = os.path.join(ROOT_DIR, "art_source")


def save_blend(rel_subpath):
    full_path = os.path.join(ART_SRC_DIR, rel_subpath)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=full_path)
    print(f"[OK] Saved source blend {full_path} ({os.path.getsize(full_path)} bytes)")


def ensure_box_uvs(bm, uv_name="UVMap", scale=1.0):
    uv_layer = bm.loops.layers.uv.get(uv_name)
    if uv_layer is None:
        uv_layer = bm.loops.layers.uv.new(uv_name)
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            cur = loop[uv_layer].uv
            if cur.length_squared > 1e-8:
                continue
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale + 0.5, co.y * scale + 0.5
            elif ax >= ay:
                u, v = co.y * scale + 0.5, co.z * scale + 0.5
            else:
                u, v = co.x * scale + 0.5, co.z * scale + 0.5
            loop[uv_layer].uv = (u, v)
    return uv_layer


def add_part_torus(bm, center, major_r, minor_r, axis=(0.0, 1.0, 0.0), major_segs=18, minor_segs=8, mat_idx=0, smooth=True):
    """True hollow open torus ring (fixes solid-disc guide ring bug!)."""
    ax = Vector(axis).normalized()
    up = Vector((0.0, 0.0, 1.0)) if abs(ax.z) < 0.95 else Vector((1.0, 0.0, 0.0))
    u_vec = ax.cross(up).normalized()
    v_vec = ax.cross(u_vec).normalized()
    c = Vector(center)
    rings = []
    for i in range(major_segs):
        theta = (i / float(major_segs)) * math.tau
        rad_dir = u_vec * math.cos(theta) + v_vec * math.sin(theta)
        ring_center = c + rad_dir * major_r
        ring = []
        for j in range(minor_segs):
            phi = (j / float(minor_segs)) * math.tau
            pt = ring_center + (rad_dir * math.cos(phi) + ax * math.sin(phi)) * minor_r
            ring.append(bm.verts.new(pt))
        rings.append(ring)
    verts = []
    for i in range(major_segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % major_segs]
        verts.extend(r0)
        for j in range(minor_segs):
            jn = (j + 1) % minor_segs
            f = bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
            f.material_index = mat_idx
            f.smooth = smooth
    return verts


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30


def make_mat(name, rgba, roughness=0.65, metallic=0.0, emission=None, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], alpha)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.999:
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        elif hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission[3]
    return mat


def add_part_box(bm, center, size, rot_euler=(0.0, 0.0, 0.0), mat_idx=0, bevel=0.0):
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    scale_m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    xf = Matrix.Translation(center) @ rot_m @ scale_m
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx
    return verts


def add_part_Limb(bm, p0, p1, r0, r1, segments=10, mat_idx=0, smooth=True):
    vec = Vector(p1) - Vector(p0)
    length = max(0.001, vec.length)
    mid = (Vector(p0) + Vector(p1)) * 0.5
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=r0,
        radius2=r1,
        depth=length,
    )
    verts = ret["verts"]
    up = Vector((0.0, 0.0, 1.0))
    rot_q = up.rotation_difference(vec.normalized())
    xf = Matrix.Translation(mid) @ rot_q.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = smooth
    return verts


def add_part_sphere(bm, center, radii, segments=14, ring_count=10, mat_idx=0, smooth=True):
    ret = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=ring_count, radius=1.0)
    verts = ret["verts"]
    scale_m = Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    xf = Matrix.Translation(center) @ scale_m
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = smooth
    return verts


def finalize_mesh(name, bm, materials):
    # Guarantee 100% of all 21 GLBs have valid world-scaled UVs (TEXCOORD_0) for PBR Albedo + NormalMap rendering!
    if not bm.loops.layers.uv:
        ensure_box_uvs(bm, "UVMap", scale=1.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def export_glb(filename, animations=False):
    os.makedirs(OUT_DIR, exist_ok=True)
    filepath = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=not animations,
        export_animations=animations,
        export_nla_strips=animations,
        export_def_bones=animations,
        export_materials="EXPORT",
    )
    print(f"[OK] Exported {filepath} ({os.path.getsize(filepath)} bytes)")


# ==============================================================================
# 1. RIGGED INDONESIAN HUMANOID ANGLER + 17 SKELETAL ANIMATIONS
# ==============================================================================
def build_angler_humanoid():
    reset_scene()

    # Consolidated 7-material mobile PBR palette:
    # 0: Skin, 1: Hair, 2: Full Front+Back Jersey Atlas, 3: Crimson Accent Trim,
    # 4: Tactical Cargo Pants, 5: Athletic Footwear/Watch/Belt, 6: Pure White Trim, 7: UV Photorealistic Face
    mat_skin = make_mat("Mat_Skin", (0.56, 0.35, 0.23), roughness=0.70)
    mat_hair = make_mat("Mat_Hair", (0.025, 0.022, 0.020), roughness=0.66)
    mat_jersey = make_mat("Mat_IndonesianJersey", (1.0, 1.0, 1.0), roughness=0.72)
    atlas_path = os.path.join(TEX_DIR, "angler_jersey_atlas.png")
    if os.path.exists(atlas_path):
        j_tex = mat_jersey.node_tree.nodes.new("ShaderNodeTexImage")
        j_tex.image = bpy.data.images.load(atlas_path)
        mat_jersey.node_tree.links.new(j_tex.outputs["Color"], mat_jersey.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    mat_accent = make_mat("Mat_ShirtAccent", (0.78, 0.10, 0.11), roughness=0.56)
    mat_pants = make_mat("Mat_Pants", (0.065, 0.070, 0.085), roughness=0.84)
    mat_shoe = make_mat("Mat_Footwear", (0.035, 0.038, 0.044), roughness=0.72)
    mat_white_trim = make_mat("Mat_EyeWhite", (0.94, 0.94, 0.92), roughness=0.45)
    mat_face = make_mat("Mat_Face", (0.56, 0.35, 0.23), roughness=0.70)
    face_path = os.path.join(TEX_DIR, "angler_face_albedo.png")
    if os.path.exists(face_path):
        f_tex = mat_face.node_tree.nodes.new("ShaderNodeTexImage")
        f_tex.image = bpy.data.images.load(face_path)
        mat_face.node_tree.links.new(f_tex.outputs["Color"], mat_face.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    mat_cap = make_mat("Mat_Cap", (0.022, 0.026, 0.036), roughness=0.76)

    body_mats = [mat_skin, mat_hair, mat_jersey, mat_accent, mat_pants, mat_shoe, mat_white_trim, mat_face]
    cap_mats = [mat_cap, mat_accent, mat_shoe]

    # Create Upgraded 27-Bone Humanoid Armature (preserves all 19 original bones + Clavicles, FingerGrip/Thumb, Toes!)
    arm_data = bpy.data.armatures.new("AnglerArmature")
    arm_obj = bpy.data.objects.new("AnglerRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def make_bone(bname, head, tail, parent_name=None, roll_target=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_name and parent_name in eb:
            b.parent = eb[parent_name]
        if roll_target is not None:
            b.align_roll(Vector(roll_target))
        return b

    make_bone("Root", (0, 0, 0), (0, 0, 0.15), None, (0, -1, 0))
    make_bone("Hips", (0, 0, 0.92), (0, 0, 1.04), "Root", (0, -1, 0))
    make_bone("Spine", (0, 0, 1.04), (0, 0, 1.22), "Hips", (0, -1, 0))
    make_bone("Chest", (0, 0, 1.22), (0, 0, 1.44), "Spine", (0, -1, 0))
    make_bone("Neck", (0, 0, 1.44), (0, 0, 1.53), "Chest", (0, -1, 0))
    make_bone("Head", (0, 0, 1.53), (0, 0, 1.74), "Neck", (0, -1, 0))

    # Clavicle -> UpperArm -> ForeArm -> Hand -> FingerGrip / Thumb (+ RodGrip on R)
    make_bone("Shoulder.R", (-0.04, 0.0, 1.40), (-0.19, 0.0, 1.40), "Chest", (0, -1, 0))
    make_bone("UpperArm.R", (-0.19, 0.0, 1.40), (-0.32, 0.0, 1.15), "Shoulder.R", (0, -1, 0))
    make_bone("ForeArm.R", (-0.32, 0.0, 1.15), (-0.36, -0.06, 0.90), "UpperArm.R", (0, -1, 0))
    make_bone("Hand.R", (-0.36, -0.06, 0.90), (-0.37, -0.14, 0.84), "ForeArm.R", (0, -1, 0))
    make_bone("FingerGrip.R", (-0.367, -0.112, 0.874), (-0.352, -0.150, 0.870), "Hand.R", (0, 0, 1))
    make_bone("Thumb.R", (-0.352, -0.084, 0.892), (-0.332, -0.130, 0.898), "Hand.R", (0, 0, 1))
    make_bone("RodGrip", (-0.365, -0.10, 0.88), (-0.365, -0.21, 0.77), "Hand.R", (0, 0, 1))

    make_bone("Shoulder.L", (0.04, 0.0, 1.40), (0.19, 0.0, 1.40), "Chest", (0, -1, 0))
    make_bone("UpperArm.L", (0.19, 0.0, 1.40), (0.32, 0.0, 1.15), "Shoulder.L", (0, -1, 0))
    make_bone("ForeArm.L", (0.32, 0.0, 1.15), (0.36, -0.06, 0.90), "UpperArm.L", (0, -1, 0))
    make_bone("Hand.L", (0.36, -0.06, 0.90), (0.37, -0.14, 0.84), "ForeArm.L", (0, -1, 0))
    make_bone("FingerGrip.L", (0.367, -0.112, 0.874), (0.352, -0.150, 0.870), "Hand.L", (0, 0, 1))
    make_bone("Thumb.L", (0.352, -0.084, 0.892), (0.332, -0.130, 0.898), "Hand.L", (0, 0, 1))

    # Legs + Toes
    make_bone("UpperLeg.R", (-0.10, 0.0, 0.92), (-0.10, 0.0, 0.50), "Hips", (0, -1, 0))
    make_bone("LowerLeg.R", (-0.10, 0.0, 0.50), (-0.10, 0.0, 0.09), "UpperLeg.R", (0, -1, 0))
    make_bone("Foot.R", (-0.10, 0.02, 0.09), (-0.10, -0.12, 0.03), "LowerLeg.R", (0, 0, 1))
    make_bone("Toe.R", (-0.10, -0.12, 0.03), (-0.10, -0.185, 0.025), "Foot.R", (0, 0, 1))

    make_bone("UpperLeg.L", (0.10, 0.0, 0.92), (0.10, 0.0, 0.50), "Hips", (0, -1, 0))
    make_bone("LowerLeg.L", (0.10, 0.0, 0.50), (0.10, 0.0, 0.09), "UpperLeg.L", (0, -1, 0))
    make_bone("Foot.L", (0.10, 0.02, 0.09), (0.10, -0.12, 0.03), "LowerLeg.L", (0, 0, 1))
    make_bone("Toe.L", (0.10, -0.12, 0.03), (0.10, -0.185, 0.025), "Foot.L", (0, 0, 1))

    bpy.ops.object.mode_set(mode="OBJECT")

    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    vert_weights = {}  # vert -> dict[bone_name, weight]

    def set_w(verts, wdict):
        for v in verts:
            vert_weights[v] = dict(wdict)

    def record(bname, verts):
        for v in verts:
            vert_weights[v] = {bname: 1.0}

    def loft(mesh, profile, material, segments=28, shape=None, cap=True):
        """Join successive elliptical sections (z, x, y, half width, half depth)."""
        rings = []
        for z, x, y, w, d in profile:
            ring = []
            for i in range(segments):
                t = math.tau * i / segments
                v = Vector((x + w * math.cos(t), y + d * math.sin(t), z))
                if shape:
                    shape(v, t)
                ring.append(mesh.verts.new(v))
            if rings:
                prev = rings[-1]
                for i in range(segments):
                    j = (i + 1) % segments
                    f = mesh.faces.new((prev[i], prev[j], ring[j], ring[i]))
                    f.material_index = material
                    f.smooth = True
            rings.append(ring)
        if cap:
            for ring in (rings[0][::-1], rings[-1]):
                cf = mesh.faces.new(ring)
                cf.material_index = material
                cf.smooth = True
        return [v for ring in rings for v in ring]

    # 1. Seamless Athletic Pelvis & Belt (blends flat into upper cargo thighs — ZERO rounded hip bulge!)
    pelvis_verts = loft(bm, [
        (0.845, 0.0, 0.004, 0.108, 0.074),
        (0.888, 0.0, 0.004, 0.152, 0.098),
        (0.935, 0.0, 0.002, 0.165, 0.114),
        (0.978, 0.0, 0.000, 0.168, 0.120),
        (1.010, 0.0, 0.000, 0.167, 0.122),
    ], material=4, segments=28)
    for v in pelvis_verts:
        if v.co.z < 0.91:
            side_b = "UpperLeg.R" if v.co.x < 0 else "UpperLeg.L"
            u = max(0.0, min(1.0, (0.91 - v.co.z) / 0.095)) * min(1.0, abs(v.co.x) / 0.05)
            vert_weights[v] = {"Hips": 1.0 - 0.65 * u, side_b: 0.65 * u}
        elif v.co.z > 0.975:
            u = (v.co.z - 0.975) / 0.035
            vert_weights[v] = {"Hips": 1.0 - 0.35 * u, "Spine": 0.35 * u}
        else:
            vert_weights[v] = {"Hips": 1.0}
    # Subtle low-profile dark belt under jersey hem
    record("Hips", loft(bm, [
        (0.985, 0.0, 0.0, 0.170, 0.127),
        (1.008, 0.0, 0.0, 0.169, 0.126),
    ], material=5, segments=24, cap=False))

    # 2. Tailored Full-Body Front + Back UV-Mapped Athletic Jersey Torso!
    # Left half of angler_jersey_atlas.png (U in [0.03..0.47]) = FRONT chest (y < 0, j >= 20)
    # Right half of angler_jersey_atlas.png (U in [0.53..0.97]) = BACK ("GALATAMA" + fish emblem, y >= 0, j < 20)
    torso_rings = [
        (0.995, 0.174, 0.134),
        (1.055, 0.176, 0.137),
        (1.115, 0.179, 0.138),
        (1.185, 0.186, 0.139),
        (1.245, 0.195, 0.143),
        (1.315, 0.207, 0.148),
        (1.372, 0.220, 0.141),
        (1.402, 0.224, 0.132),
        (1.424, 0.202, 0.118),
        (1.444, 0.156, 0.102),
        (1.466, 0.090, 0.078),
    ]
    t_segs = 44
    previous = None
    for z, width, depth in torso_rings:
        ring = []
        for j in range(t_segs):
            theta = math.tau * j / t_segs
            ct, st = math.cos(theta), math.sin(theta)
            # Subtle athletic chest contour & natural jersey folds
            pec = 0.008 * math.exp(-((z - 1.32) / 0.065) ** 2) * max(0.0, -st) * (0.4 + 0.6 * math.sin(abs(ct) * math.pi))
            fold = 0.0028 * math.sin(theta * 9 + z * 24) + 0.0020 * math.cos(theta * 14 - z * 42)
            vx = (width + fold) * ct
            vy = (depth + fold + pec) * st
            v = bm.verts.new((vx, vy, z))
            ring.append(v)
            # Smooth Hips <-> Spine <-> Chest <-> Shoulder blend!
            if z < 1.08:
                u = max(0.0, min(1.0, (z - 0.995) / 0.085))
                vert_weights[v] = {"Hips": 1.0 - u, "Spine": u}
            elif z < 1.26:
                u = max(0.0, min(1.0, (z - 1.15) / 0.11))
                vert_weights[v] = {"Spine": 1.0 - u, "Chest": u}
            else:
                sh_w = max(0.0, min(0.45, (z - 1.35) / 0.08)) * max(0.0, min(1.0, (abs(vx) - 0.11) / 0.09))
                if sh_w > 0.02:
                    sh_b = "Shoulder.R" if vx < 0 else "Shoulder.L"
                    vert_weights[v] = {"Chest": 1.0 - sh_w, sh_b: sh_w}
                else:
                    vert_weights[v] = {"Chest": 1.0}
        if previous:
            half_s = t_segs // 2
            for j in range(t_segs):
                k = (j + 1) % t_segs
                face = bm.faces.new((previous[j], previous[k], ring[k], ring[j]))
                face.smooth = True
                face.material_index = 2  # Mat_IndonesianJersey on BOTH front & back!
                is_back = (j < half_s)
                for loop in face.loops:
                    co = loop.vert.co
                    v_coord = max(0.02, min(0.98, (co.z - 1.00) / 0.466))
                    if is_back:
                        # Back half (+Y): U in [0.53..0.97], left-to-right viewing from behind
                        u_norm = max(0.0, min(1.0, 0.5 - co.x / 0.43))
                        u_coord = 0.53 + u_norm * 0.44
                    else:
                        # Front half (-Y): U in [0.03..0.47], left-to-right viewing from front
                        u_norm = max(0.0, min(1.0, 0.5 + co.x / 0.43))
                        u_coord = 0.03 + u_norm * 0.44
                    loop[uv].uv = (u_coord, v_coord)
        previous = ring
    # Clean tucked dark athletic collar rib (zero jagged red edge above zipper!)
    record("Chest", loft(bm, [
        (1.454, 0.0, 0.002, 0.094, 0.080),
        (1.470, 0.0, 0.002, 0.085, 0.074),
    ], material=5, segments=28, cap=False))

    def head_section(rows, material, shape=None):
        record("Head", loft(bm, [(z, 0, y, w, d) for z, y, w, d in rows], material, 36, shape))

    # 3. Sculpted Neck, Face, Hair & Raised Baseball Cap (ZERO visor eyebrow clipping!)
    neck_v = loft(bm, [
        (1.418, 0, 0.004, 0.120, 0.086),
        (1.456, 0, 0.002, 0.084, 0.072),
        (1.489, 0, -0.003, 0.065, 0.065),
        (1.540, 0, -0.014, 0.059, 0.065),
        (1.576, 0, -0.020, 0.063, 0.070),
    ], material=0, segments=26)
    for v in neck_v:
        if v.co.z < 1.46:
            u = max(0.0, min(1.0, (v.co.z - 1.42) / 0.04))
            vert_weights[v] = {"Chest": 1.0 - u, "Neck": u}
        elif v.co.z > 1.53:
            u = max(0.0, min(1.0, (v.co.z - 1.53) / 0.045))
            vert_weights[v] = {"Neck": 1.0 - u, "Head": u}
        else:
            vert_weights[v] = {"Neck": 1.0}

    def face_planes(v, t):
        if v.y < -0.045:
            sockets = math.exp(-((abs(v.x) - 0.032) / 0.020) ** 2 - ((v.z - 1.637) / 0.011) ** 2)
            brow = math.exp(-((abs(v.x) - 0.029) / 0.030) ** 2 - ((v.z - 1.654) / 0.009) ** 2)
            cheeks = math.exp(-((abs(v.x) - 0.054) / 0.024) ** 2 - ((v.z - 1.608) / 0.018) ** 2)
            jaw = math.exp(-((abs(v.x) - 0.048) / 0.026) ** 2 - ((v.z - 1.545) / 0.020) ** 2)
            philtrum = math.exp(-(v.x / 0.007) ** 2 - ((v.z - 1.578) / 0.009) ** 2)
            v.y += sockets * 0.0078 - brow * 0.0048 - cheeks * 0.0050 - jaw * 0.0032 + philtrum * 0.0022 - 0.0072 * math.cos(t) ** 2

    # 3B. Sculpted Head & UV-Projected Photorealistic Indonesian Male Face (Mat_Face = index 7, ZERO clay spheres!)
    head_verts = loft(bm, [(z, 0, y, w, d) for z, y, w, d in [
        (1.500, -0.076, 0.026, 0.024), (1.512, -0.068, 0.044, 0.042),
        (1.532, -0.042, 0.060, 0.070), (1.554, -0.028, 0.070, 0.084),
        (1.578, -0.020, 0.075, 0.092), (1.604, -0.018, 0.080, 0.098),
        (1.628, -0.016, 0.082, 0.099), (1.644, -0.015, 0.080, 0.098),
        (1.658, -0.015, 0.081, 0.101), (1.684, -0.012, 0.082, 0.102),
        (1.714, -0.006, 0.078, 0.092), (1.742, 0.000, 0.059, 0.069),
        (1.756, 0.000, 0.022, 0.030),
    ]], material=7, segments=40, shape=face_planes)
    record("Head", head_verts)
    # Project orthographic front face UVs onto angler_face_albedo.png (back/sides cleanly sample outer skin border!)
    head_vset = set(head_verts)
    for f in bm.faces:
        if f.material_index == 7 and all(v in head_vset for v in f.verts):
            fc_y = sum(v.co.y for v in f.verts) / len(f.verts)
            for lp in f.loops:
                co = lp.vert.co
                if fc_y < -0.022:
                    fu = max(0.03, min(0.97, 0.5 + co.x / 0.146))
                    fv = max(0.03, min(0.97, (co.z - 1.500) / 0.214))
                    lp[uv].uv = (fu, fv)
                else:
                    lp[uv].uv = (0.04, 0.50)

    # Subtle sculpted nose bridge & nostrils blended into Mat_Face UVs
    nose_v = loft(bm, [(z, 0, y, w, d) for z, y, w, d in [
        (1.588, -0.106, 0.012, 0.008), (1.596, -0.115, 0.013, 0.013),
        (1.606, -0.114, 0.010, 0.014), (1.628, -0.109, 0.0075, 0.009),
        (1.644, -0.105, 0.007, 0.007),
    ]], material=7, segments=20)
    record("Head", nose_v)
    nose_vset = set(nose_v)
    for f in bm.faces:
        if f.material_index == 7 and all(v in nose_vset for v in f.verts):
            for lp in f.loops:
                co = lp.vert.co
                fu = max(0.03, min(0.97, 0.5 + co.x / 0.146))
                fv = max(0.03, min(0.97, (co.z - 1.500) / 0.214))
                lp[uv].uv = (fu, fv)

    for side in (-1, 1):
        # Sculpted ears & natural sideburn taper
        record("Head", add_part_sphere(bm, (side * 0.082, -0.002, 1.604), (0.011, 0.017, 0.030), mat_idx=0))
        record("Head", add_part_sphere(bm, (side * 0.083, 0.005, 1.618), (0.010, 0.011, 0.018), mat_idx=0))
        record("Head", add_part_Limb(bm, (side * 0.081, -0.018, 1.650), (side * 0.080, -0.022, 1.598), 0.0052, 0.0026, segments=6, mat_idx=1))

    def hairline(v, t):
        fade = max(0, (1.662 - v.z) / 0.125)
        v.z += fade * (0.016 * math.cos(t) ** 2 + 0.0025 * math.sin(19 * t))
        if math.sin(t) < 0.18:
            v.z += max(0, 1.658 - v.z) * min(1, (0.18 - math.sin(t)) * 5)

    head_section([
        (1.534, 0.006, 0.056, 0.054), (1.552, 0.006, 0.073, 0.067),
        (1.582, 0.003, 0.083, 0.078), (1.608, 0.002, 0.087, 0.086),
        (1.638, -0.002, 0.089, 0.099), (1.668, -0.008, 0.090, 0.107),
        (1.694, -0.009, 0.084, 0.101),
    ], 1, hairline)

    # 4. Sculpted Sleeves, Athletic Arms, Sports Watch & Articulated Rigged Hands (FingerGrip + Thumb!)
    for side, sgn in (("R", -1.0), ("L", 1.0)):
        # Jersey sleeve mapped cleanly onto dark athletic knit swatch of jersey atlas!
        slv_v = loft(bm, [(z, sgn * x, y, w, d) for z, x, y, w, d in [
            (1.230, 0.276, 0.0, 0.056, 0.058),
            (1.280, 0.250, 0.0, 0.062, 0.065),
            (1.340, 0.221, 0.0, 0.066, 0.073),
            (1.390, 0.191, 0.0, 0.068, 0.080),
            (1.416, 0.178, 0.0, 0.063, 0.069),
            (1.433, 0.162, 0.0, 0.047, 0.049),
            (1.439, 0.150, 0.0, 0.026, 0.033),
        ]], material=2, segments=20)
        for v in slv_v:
            # Smooth clavicle <-> upper arm <-> chest blend so shoulder NEVER creases or pinches!
            sh_u = max(0.0, min(1.0, (v.co.z - 1.34) / 0.09)) * max(0.0, min(1.0, (0.25 - abs(v.co.x)) / 0.10))
            if sh_u > 0.02:
                vert_weights[v] = {f"UpperArm.{side}": 1.0 - sh_u, f"Shoulder.{side}": sh_u * 0.65, "Chest": sh_u * 0.35}
            else:
                vert_weights[v] = {f"UpperArm.{side}": 1.0}
            for f in v.link_faces:
                for lp in f.loops:
                    lp[uv].uv = (0.24, 0.45)  # Clean dark dry-fit charcoal fabric swatch!

        # Crisp red + white sleeve cuff trim matching turnaround sheet!
        record(f"UpperArm.{side}", loft(bm, [(z, sgn * x, y, w, d) for z, x, y, w, d in [
            (1.228, 0.276, 0.0, 0.058, 0.060),
            (1.247, 0.267, 0.0, 0.061, 0.063),
        ]], material=3, segments=20, cap=False))
        record(f"UpperArm.{side}", loft(bm, [(z, sgn * x, y, w, d) for z, x, y, w, d in [
            (1.248, 0.266, 0.0, 0.061, 0.064),
            (1.255, 0.262, 0.0, 0.062, 0.064),
        ]], material=6, segments=20, cap=False))

        # Continuous anatomical bicep -> elbow -> sculpted muscular forearm -> wrist (smooth elbow blend!)
        arm_skin = loft(bm, [(z, sgn * x, y, w, d) for z, x, y, w, d in [
            (0.892, 0.362, -0.065, 0.029, 0.024),
            (0.935, 0.356, -0.054, 0.031, 0.026),
            (1.010, 0.343, -0.034, 0.037, 0.034),
            (1.078, 0.332, -0.017, 0.046, 0.043),
            (1.116, 0.326, -0.008, 0.045, 0.042),
            (1.152, 0.319, 0.000, 0.042, 0.041),
            (1.186, 0.304, 0.000, 0.046, 0.046),
            (1.245, 0.268, 0.000, 0.051, 0.052),
        ]], material=0, segments=20)
        for v in arm_skin:
            if v.co.z < 1.11:
                vert_weights[v] = {f"ForeArm.{side}": 1.0}
            elif v.co.z > 1.19:
                vert_weights[v] = {f"UpperArm.{side}": 1.0}
            else:
                u = (v.co.z - 1.11) / 0.08
                vert_weights[v] = {f"ForeArm.{side}": 1.0 - u, f"UpperArm.{side}": u}

        if side == "L":
            # Slim low-profile matte sports wristwatch
            record("ForeArm.L", loft(bm, [(z, x, y, w, d) for z, x, y, w, d in [
                (0.922, 0.357, -0.055, 0.0315, 0.0275),
                (0.942, 0.355, -0.051, 0.0320, 0.0280),
            ]], material=5, segments=18, cap=False))
            record("ForeArm.L", add_part_Limb(bm, (0.378, -0.054, 0.932), (0.388, -0.054, 0.932), 0.014, 0.014, segments=14, mat_idx=5))

        # Sculpted Palm + Knuckle Bridge (Hand.{side}) + Rigged Articulated Fingers (FingerGrip.{side}) + Opposable Thumb (Thumb.{side})!
        record(f"Hand.{side}", add_part_sphere(bm, (sgn * 0.365, -0.094, 0.874), (0.026, 0.047, 0.032), segments=14, ring_count=10, mat_idx=0))
        record(f"Hand.{side}", add_part_sphere(bm, (sgn * 0.367, -0.116, 0.874), (0.021, 0.015, 0.027), segments=10, ring_count=8, mat_idx=0))
        for digit in range(4):
            z = 0.892 - 0.0145 * digit
            reach = 0.152 - 0.005 * abs(digit - 1)
            r_base = 0.0086 - 0.0005 * digit
            p0 = (sgn * 0.369, -0.112, z)
            p1 = (sgn * 0.365, -(reach - 0.010), z + 0.001)
            p2 = (sgn * 0.351, -reach, z - 0.002)
            p3 = (sgn * 0.337, -(reach - 0.011), z - 0.004)
            set_w(add_part_Limb(bm, p0, p1, r_base, r_base * 0.90, segments=8, mat_idx=0), {f"Hand.{side}": 0.35, f"FingerGrip.{side}": 0.65})
            record(f"FingerGrip.{side}", add_part_Limb(bm, p1, p2, r_base * 0.88, r_base * 0.78, segments=8, mat_idx=0))
            record(f"FingerGrip.{side}", add_part_Limb(bm, p2, p3, r_base * 0.76, r_base * 0.62, segments=8, mat_idx=0))
        set_w(add_part_Limb(bm, (sgn * 0.352, -0.084, 0.892), (sgn * 0.340, -0.114, 0.904), 0.0130, 0.0102, segments=8, mat_idx=0), {f"Hand.{side}": 0.35, f"Thumb.{side}": 0.65})
        record(f"Thumb.{side}", add_part_Limb(bm, (sgn * 0.340, -0.114, 0.904), (sgn * 0.332, -0.132, 0.898), 0.0100, 0.0080, segments=8, mat_idx=0))

    # 5. Continuous Anatomical Cargo Pants Legs (ZERO glued sphere knees!) + Sculpted Athletic Sneakers (ZERO white bricks!)
    for side, sgn in (("R", -1.0), ("L", 1.0)):
        # Smooth continuous lofted outdoor cargo trouser leg from hip (z=0.92) -> thigh -> contoured knee -> calf -> cuff (z=0.115)
        leg_rows = [
            (0.945, sgn * 0.088,  0.003, 0.086, 0.094),
            (0.865, sgn * 0.095,  0.002, 0.088, 0.092),
            (0.750, sgn * 0.100,  0.000, 0.083, 0.084),
            (0.630, sgn * 0.102, -0.002, 0.076, 0.077),
            (0.540, sgn * 0.102, -0.005, 0.070, 0.072),
            (0.500, sgn * 0.102, -0.008, 0.068, 0.071),
            (0.455, sgn * 0.102, -0.004, 0.067, 0.069),
            (0.360, sgn * 0.102,  0.004, 0.066, 0.068),
            (0.240, sgn * 0.102,  0.002, 0.058, 0.060),
            (0.140, sgn * 0.102,  0.000, 0.052, 0.054),
            (0.115, sgn * 0.102, -0.002, 0.050, 0.052),
        ]
        def trouser_creases(v, t):
            # Subtle natural cargo fabric knee crease & outer seam line
            knee_bump = math.exp(-((v.z - 0.50) / 0.05) ** 2)
            v.x += 0.0022 * math.sin(v.z * 32.0 + t * 2.0) * (1.0 - 0.5 * knee_bump)
            v.y += 0.0025 * math.cos(v.z * 26.0) * knee_bump

        leg_v = loft(bm, leg_rows, material=4, segments=22, shape=trouser_creases)
        for v in leg_v:
            if v.co.z > 0.86:
                u = max(0.0, min(1.0, (v.co.z - 0.86) / 0.06))
                vert_weights[v] = {f"UpperLeg.{side}": 1.0 - 0.45 * u, "Hips": 0.45 * u}
            elif v.co.z > 0.55:
                vert_weights[v] = {f"UpperLeg.{side}": 1.0}
            elif v.co.z < 0.45:
                vert_weights[v] = {f"LowerLeg.{side}": 1.0}
            else:
                # Smooth 10cm knee bend zone!
                u = (v.co.z - 0.45) / 0.10
                vert_weights[v] = {f"LowerLeg.{side}": 1.0 - u, f"UpperLeg.{side}": u}

        # Sleek flush tactical cargo side pocket hugging outer thigh contour (zero sticking out when seated!)
        record(f"UpperLeg.{side}", add_part_box(bm, (sgn * 0.174, 0.002, 0.675), (0.012, 0.082, 0.118), rot_euler=(0.0, sgn * 0.06, 0.0), mat_idx=4))
        record(f"UpperLeg.{side}", add_part_box(bm, (sgn * 0.178, 0.002, 0.726), (0.009, 0.084, 0.022), rot_euler=(0.0, sgn * 0.06, 0.0), mat_idx=5))

        # Dark athletic sock bridging pant cuff into sneaker collar (clean outdoor look!)
        ankle_v = loft(bm, [
            (0.068, sgn * 0.102, 0.002, 0.044, 0.046),
            (0.128, sgn * 0.102, 0.000, 0.046, 0.048),
        ], material=5, segments=16)
        for v in ankle_v:
            u = max(0.0, min(1.0, (v.co.z - 0.068) / 0.055))
            vert_weights[v] = {f"Foot.{side}": 1.0 - u, f"LowerLeg.{side}": u}

        # Contoured Outdoor Fishing Sneaker (dark charcoal sculpted outsole + upper + sleek red accent trim!)
        shoe_v = loft(bm, [
            (0.002, sgn * 0.102, -0.056, 0.049, 0.120),
            (0.020, sgn * 0.102, -0.058, 0.051, 0.126),
            (0.038, sgn * 0.102, -0.055, 0.049, 0.118),
            (0.058, sgn * 0.102, -0.038, 0.046, 0.095),
            (0.076, sgn * 0.102, -0.012, 0.045, 0.068),
            (0.092, sgn * 0.102,  0.002, 0.045, 0.052),
        ], material=5, segments=20)
        for v in shoe_v:
            if v.co.y < -0.115:
                u = max(0.0, min(1.0, (-0.115 - v.co.y) / 0.055))
                vert_weights[v] = {f"Foot.{side}": 1.0 - u, f"Toe.{side}": u}
            else:
                vert_weights[v] = {f"Foot.{side}": 1.0}
        # Flush sporty crimson heel trim tucked tightly into midsole
        record(f"Foot.{side}", add_part_box(bm, (sgn * 0.102, 0.048, 0.030), (0.068, 0.014, 0.012), mat_idx=3))

    # Ensure 100% of body mesh vertices have valid UVs (TEXCOORD_0 everywhere!)
    ensure_box_uvs(bm, "UVMap", scale=1.5)
    bm.verts.index_update()
    bm.verts.ensure_lookup_table()
    # Build normalized per-bone weight lists (strictly <= 4 influences per vertex!)
    bone_vmap = {}
    for v, wdict in vert_weights.items():
        items = sorted(((bn, w) for bn, w in wdict.items() if w > 0.001), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in items) or 1.0
        for bn, w in items:
            bone_vmap.setdefault(bn, []).append((v.index, w / tot))

    body_obj = finalize_mesh("AnglerBodyMesh", bm, body_mats)
    for bname, pairs in bone_vmap.items():
        vg = body_obj.vertex_groups.new(name=bname)
        for vidx, wval in pairs:
            vg.add([vidx], wval, "REPLACE")

    # Anatomical Female Sculpt Variant (AnglerFemaleBodyMesh) sharing identical 27-bone armature, UVs & animations!
    female_mesh_data = body_obj.data.copy()
    female_mesh_data.name = "AnglerFemaleBodyMeshData"
    female_obj = bpy.data.objects.new("AnglerFemaleBodyMesh", female_mesh_data)
    bpy.context.collection.objects.link(female_obj)
    for v in female_mesh_data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        # 1. Slender sculpted shoulders (z in 1.26..1.48)
        sh_w = math.exp(-((z - 1.37) / 0.11) ** 2)
        x *= (1.0 - 0.10 * sh_w)
        # 2. Tapered athletic waist (z in 0.98..1.23)
        waist_w = math.exp(-((z - 1.10) / 0.085) ** 2)
        if abs(x) < 0.22:
            x *= (1.0 - 0.14 * waist_w)
            y *= (1.0 - 0.11 * waist_w)
        # 3. Contoured feminine chest curve (front is -Y, z in 1.21..1.35)
        if y < -0.02 and abs(x) < 0.14:
            bust_z = math.exp(-((z - 1.28) / 0.055) ** 2)
            bust_x = math.exp(-((abs(x) - 0.058) / 0.045) ** 2)
            y -= 0.026 * bust_z * bust_x
            z -= 0.004 * bust_z * bust_x
        # 4. Balanced athletic hip silhouette (z in 0.80..1.00)
        hip_w = math.exp(-((z - 0.90) / 0.095) ** 2)
        x *= (1.0 + 0.075 * hip_w)
        y *= (1.0 + 0.045 * hip_w)
        # 5. Softer jawline & slimmer neck (z in 1.46..1.60)
        jaw_w = math.exp(-((z - 1.53) / 0.065) ** 2)
        x *= (1.0 - 0.065 * jaw_w)
        v.co = Vector((x, y, z))
    female_mesh_data.update()
    for bname, pairs in bone_vmap.items():
        vg = female_obj.vertex_groups.new(name=bname)
        for vidx, wval in pairs:
            vg.add([vidx], wval, "REPLACE")

    # 4 Sculpted 3D Hairstyle Meshes (rigged to Head / Neck so all 24+ animations follow naturally!)
    hair_mats = [mat_hair, mat_accent]
    def make_hair_obj(hname, bm_h, neck_tail=False):
        ensure_box_uvs(bm_h, "UVMap", scale=3.5)
        hobj = finalize_mesh(hname, bm_h, hair_mats)
        vg_h = hobj.vertex_groups.new(name="Head")
        vg_n = hobj.vertex_groups.new(name="Neck")
        for idx_v, vv in enumerate(hobj.data.vertices):
            if neck_tail and vv.co.z < 1.54:
                nw = min(0.65, max(0.0, (1.54 - vv.co.z) / 0.22))
                vg_h.add([idx_v], 1.0 - nw, "REPLACE")
                vg_n.add([idx_v], nw, "REPLACE")
            else:
                vg_h.add([idx_v], 1.0, "REPLACE")
        return hobj

    # Hairstyle 1: Clean Indonesian Short Cut (Cepak Rapi — full sculpted cranial cap with clean forehead fringe)
    bm_hs = bmesh.new()
    hs_prof = [
        (1.662, 0.0, 0.008, 0.095, 0.108),
        (1.690, 0.0, 0.004, 0.097, 0.111),
        (1.720, 0.0, 0.000, 0.092, 0.106),
        (1.746, 0.0, 0.002, 0.074, 0.086),
        (1.764, 0.0, 0.005, 0.042, 0.050),
        (1.772, 0.0, 0.006, 0.008, 0.010),
    ]
    loft(bm_hs, hs_prof, 0, 28)
    hair_short_obj = make_hair_obj("HairShortMesh", bm_hs)

    # Hairstyle 2: Modern Swept Side-Part (Belah Samping — sleek natural layered crown + gentle side sweep)
    bm_hp = bmesh.new()
    hp_prof = [
        (1.660, 0.0, 0.006, 0.096, 0.110),
        (1.688, 0.0, 0.002, 0.099, 0.114),
        (1.722, -0.005, -0.002, 0.096, 0.111),
        (1.750, -0.006, -0.002, 0.078, 0.092),
        (1.768, -0.004, 0.002, 0.046, 0.056),
        (1.778, 0.0, 0.004, 0.010, 0.012),
    ]
    loft(bm_hp, hp_prof, 0, 28, lambda v, t: setattr(v, "z", v.z + (0.012 * max(0.0, -math.sin(t)) * (1.0 - abs(math.cos(t) + 0.25) * 0.5))))
    hair_side_obj = make_hair_obj("HairSidePartMesh", bm_hp)

    # Hairstyle 3: Athletic High Ponytail (Kuncir Kuda — full sleek swept-back crown covering forehead + hair tie + cascading ponytail!)
    bm_pt = bmesh.new()
    pt_crown = [
        (1.656, 0.0, 0.006, 0.096, 0.110),
        (1.686, 0.0, 0.002, 0.099, 0.114),
        (1.720, 0.0, 0.000, 0.094, 0.109),
        (1.748, 0.0, 0.004, 0.076, 0.088),
        (1.766, 0.0, 0.008, 0.044, 0.052),
        (1.774, 0.0, 0.010, 0.009, 0.010),
    ]
    loft(bm_pt, pt_crown, 0, 28, lambda v, t: setattr(v, "z", v.z - (0.014 if math.sin(t) < -0.55 and v.z < 1.675 else 0.0)))
    # Hair tie elastic band at rear crown
    add_part_Limb(bm_pt, (0.0, 0.098, 1.672), (0.0, 0.120, 1.666), 0.030, 0.030, segments=14, mat_idx=1)
    # Cascading sculpted ponytail curved smoothly behind head/neck
    pt_pts = [(0.118, 1.664, 0.032), (0.154, 1.636, 0.042), (0.174, 1.572, 0.038), (0.166, 1.495, 0.030), (0.150, 1.418, 0.020), (0.138, 1.360, 0.009)]
    for pi in range(len(pt_pts) - 1):
        y0, z0, r0 = pt_pts[pi]
        y1, z1, r1 = pt_pts[pi + 1]
        add_part_Limb(bm_pt, (0.0, y0, z0), (0.0, y1, z1), r0, r1, segments=14, mat_idx=0)
    hair_pony_obj = make_hair_obj("HairPonytailMesh", bm_pt, neck_tail=True)

    # Hairstyle 4: Layered Chin-Length Bob (Bob Sebahu — full dome + continuous sleek side & rear curtain!)
    bm_bb = bmesh.new()
    loft(bm_bb, pt_crown, 0, 28)
    for sx in (-1.0, 1.0):
        add_part_Limb(bm_bb, (sx * 0.088, -0.012, 1.672), (sx * 0.092, -0.004, 1.505), 0.032, 0.026, segments=12, mat_idx=0)
        add_part_Limb(bm_bb, (sx * 0.072, 0.050, 1.665), (sx * 0.080, 0.062, 1.495), 0.036, 0.030, segments=12, mat_idx=0)
    add_part_Limb(bm_bb, (0.0, 0.088, 1.665), (0.0, 0.096, 1.490), 0.068, 0.058, segments=16, mat_idx=0)
    hair_bob_obj = make_hair_obj("HairBobMesh", bm_bb, neck_tail=True)

    # Separate Baseball Cap Mesh (raised +1.6cm above eyebrows so zero clipping!)
    bm_cap = bmesh.new()
    def panels(v, t):
        v.z += 0.005 * math.sin(t) - 0.0014 * math.cos(6 * t)
    crown = [
        (1.662, 0, -0.009, 0.092, 0.112), (1.680, 0, -0.009, 0.094, 0.114),
        (1.716, 0, -0.009, 0.093, 0.113), (1.738, 0, -0.007, 0.087, 0.106),
        (1.760, 0, -0.004, 0.072, 0.084), (1.774, 0, -0.004, 0.047, 0.058),
        (1.782, 0, -0.004, 0.009, 0.010),
    ]
    loft(bm_cap, crown, 0, 36, panels)
    add_part_sphere(bm_cap, (0, -0.004, 1.784), (0.009, 0.009, 0.004), mat_idx=0)
    previous = None
    for i in range(25):
        u = i / 12.0 - 1.0
        x = u * 0.092
        y = -0.074 - 0.118 * math.sqrt(max(0.0, 1.0 - u * u))
        z = 1.663 - 0.024 * u * u
        row = [bm_cap.verts.new(v) for v in [(x, -0.045, z), (x, y, z - 0.007), (x, y, z - 0.012), (x, -0.045, z - 0.005)]]
        if previous:
            for k in range(4):
                j = (k + 1) % 4
                f = bm_cap.faces.new((previous[k], previous[j], row[j], row[k]))
                f.material_index = 1 if k == 1 else 0
                f.smooth = (k != 1)
        previous = row
    add_part_box(bm_cap, (0, 0.104, 1.680), (0.070, 0.005, 0.014), mat_idx=2)
    ensure_box_uvs(bm_cap, "UVMap", scale=3.0)
    cap_obj = finalize_mesh("HatCapMesh", bm_cap, cap_mats)
    vg_cap = cap_obj.vertex_groups.new(name="Head")
    vg_cap.add(list(range(len(cap_obj.data.vertices))), 1.0, "REPLACE")

    # Blinkable 3D Eyelid Shutters
    bm_lid = bmesh.new()
    for sx in (-1.0, 1.0):
        add_part_sphere(bm_lid, (sx * 0.032, -0.105, 1.635), (0.0160, 0.0080, 0.0084), segments=12, ring_count=8, mat_idx=0)
    ensure_box_uvs(bm_lid, "UVMap", scale=4.0)
    eyelid_obj = finalize_mesh("EyelidBlinkMesh", bm_lid, [mat_skin])
    vg_lid = eyelid_obj.vertex_groups.new(name="Head")
    vg_lid.add(list(range(len(eyelid_obj.data.vertices))), 1.0, "REPLACE")

    for child_mesh in (body_obj, female_obj, cap_obj, eyelid_obj, hair_short_obj, hair_side_obj, hair_pony_obj, hair_bob_obj):
        child_mesh.parent = arm_obj
        mod = child_mesh.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj

    _author_humanoid_animations(arm_obj)
    save_blend("characters/angler_humanoid.blend")
    # Unlink embedded PNGs before GLB export so Godot loads res://assets/textures/* directly (zero duplicate PNGs!)
    for m_strip in (mat_jersey, mat_face):
        for node in list(m_strip.node_tree.nodes):
            if node.type == "TEX_IMAGE":
                m_strip.node_tree.nodes.remove(node)
    export_glb("angler_humanoid.glb", animations=True)


def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _key_pose(arm_obj, frame, bones_rot_deg, hips_loc=None):
    _reset_pose(arm_obj)
    if hips_loc is not None:
        arm_obj.pose.bones["Hips"].location = Vector(hips_loc)
    for bname, deg_xyz in bones_rot_deg.items():
        pb = arm_obj.pose.bones[bname]
        pb.rotation_euler = Euler((math.radians(deg_xyz[0]), math.radians(deg_xyz[1]), math.radians(deg_xyz[2])), "XYZ")
    for pb in arm_obj.pose.bones:
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        if pb.name == "Hips":
            pb.keyframe_insert(data_path="location", frame=frame)


def _push_action_to_nla(arm_obj, name, end_frame):
    act = arm_obj.animation_data.action
    act.name = name
    act.use_fake_user = True
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_start = 1
    strip.action_frame_end = end_frame
    arm_obj.animation_data.action = None


def _new_action(arm_obj, name):
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = act
    return act


def _author_humanoid_animations(arm_obj):
    # Deterministic bone axes (via align_roll):
    # Torso/Head (+Z up, +Z_bone = -Y forward, +X_bone = +X left):
    #   +X rot leans torso FORWARD (-Y), -X rot leans torso BACKWARD (+Y); Z rot twists left/right.
    # Arm/Leg bones (+Y_bone down, +Z_bone = -Y forward, +X_bone = -X right):
    #   +X rot lifts arm/leg FORWARD (-Y), -X rot swings arm/leg BACKWARD (+Y).
    #   +Z rot swings bone toward +X (inward for Right arm, outward for Left arm).
    #   -Z rot swings bone toward -X (inward for Left arm, outward for Right arm).
    seated_hips = (0.0, -0.38, -0.06)
    seated_legs = {
        "UpperLeg.R": (86, 0, -4),
        "LowerLeg.R": (-84, 0, 0),
        "Foot.R": (6, 0, 0),
        "UpperLeg.L": (86, 0, 4),
        "LowerLeg.L": (-84, 0, 0),
        "Foot.L": (6, 0, 0),
    }
    # Two-handed spinning rod grip: Right hand grips reel seat in front-right chest,
    # Left hand reaches inward across torso to spinning reel crank / foregrip,
    # and Hand.R wrist (-Z) aligns RodGrip straight forward (X ~ 0, -Y pond, +Z upward)!
    rod_arms_hold = {
        "Shoulder.R": (2, 0, 5),
        "UpperArm.R": (46, 0, 24),
        "ForeArm.R": (36, -8, 14),
        "Hand.R": (-8, 6, -34),
        "FingerGrip.R": (0, 0, 42),
        "Thumb.R": (0, 0, -24),
        "Shoulder.L": (2, 0, -5),
        "UpperArm.L": (32, 0, -44),
        "ForeArm.L": (38, 10, -28),
        "Hand.L": (-4, 0, 24),
        "FingerGrip.L": (0, 0, -40),
        "Thumb.L": (0, 0, 22),
    }

    # 1. idle_standing
    _new_action(arm_obj, "idle_standing")
    _key_pose(arm_obj, 1, {"Spine": (0, 0, 0), "Chest": (-1, 0, 0), "UpperArm.R": (4, 0, 6), "UpperArm.L": (4, 0, -6)})
    _key_pose(arm_obj, 20, {"Spine": (2, 0, 1), "Chest": (2, 0, 0), "Head": (-2, 0, -2), "UpperArm.R": (6, 0, 6), "UpperArm.L": (6, 0, -6)}, (0, 0, 0.012))
    _key_pose(arm_obj, 40, {"Spine": (0, 0, 0), "Chest": (-1, 0, 0), "UpperArm.R": (4, 0, 6), "UpperArm.L": (4, 0, -6)})
    _push_action_to_nla(arm_obj, "idle_standing", 40)

    # 2. walking (24-frame seamless stride)
    _new_action(arm_obj, "walking")
    _key_pose(arm_obj, 1, {"UpperLeg.R": (28, 0, 0), "LowerLeg.R": (-10, 0, 0), "UpperLeg.L": (-24, 0, 0), "LowerLeg.L": (-22, 0, 0), "UpperArm.R": (-20, 0, 8), "ForeArm.R": (18, 0, 0), "UpperArm.L": (24, 0, -8), "ForeArm.L": (22, 0, 0), "Chest": (3, 0, 4)}, (0, 0, -0.02))
    _key_pose(arm_obj, 7, {"UpperLeg.R": (6, 0, 0), "LowerLeg.R": (-4, 0, 0), "UpperLeg.L": (4, 0, 0), "LowerLeg.L": (-36, 0, 0), "UpperArm.R": (0, 0, 8), "UpperArm.L": (0, 0, -8)}, (0, 0, 0.025))
    _key_pose(arm_obj, 13, {"UpperLeg.R": (-24, 0, 0), "LowerLeg.R": (-22, 0, 0), "UpperLeg.L": (28, 0, 0), "LowerLeg.L": (-10, 0, 0), "UpperArm.R": (24, 0, 8), "ForeArm.R": (22, 0, 0), "UpperArm.L": (-20, 0, -8), "ForeArm.L": (18, 0, 0), "Chest": (3, 0, -4)}, (0, 0, -0.02))
    _key_pose(arm_obj, 19, {"UpperLeg.R": (4, 0, 0), "LowerLeg.R": (-36, 0, 0), "UpperLeg.L": (6, 0, 0), "LowerLeg.L": (-4, 0, 0), "UpperArm.R": (0, 0, 8), "UpperArm.L": (0, 0, -8)}, (0, 0, 0.025))
    _key_pose(arm_obj, 25, {"UpperLeg.R": (28, 0, 0), "LowerLeg.R": (-10, 0, 0), "UpperLeg.L": (-24, 0, 0), "LowerLeg.L": (-22, 0, 0), "UpperArm.R": (-20, 0, 8), "ForeArm.R": (18, 0, 0), "UpperArm.L": (24, 0, -8), "ForeArm.L": (22, 0, 0), "Chest": (3, 0, 4)}, (0, 0, -0.02))
    _push_action_to_nla(arm_obj, "walking", 25)

    # 2B. walk_brisk (energetic faster jog/stride for BlendSpace1D velocity blending!)
    _new_action(arm_obj, "walk_brisk")
    _key_pose(arm_obj, 1, {"UpperLeg.R": (38, 0, 0), "LowerLeg.R": (-16, 0, 0), "UpperLeg.L": (-34, 0, 0), "LowerLeg.L": (-34, 0, 0), "UpperArm.R": (-32, 0, 8), "ForeArm.R": (32, 0, 0), "UpperArm.L": (36, 0, -8), "ForeArm.L": (34, 0, 0), "Spine": (6, 0, 0), "Chest": (6, 0, 6)}, (0, 0, -0.032))
    _key_pose(arm_obj, 6, {"UpperLeg.R": (10, 0, 0), "LowerLeg.R": (-8, 0, 0), "UpperLeg.L": (8, 0, 0), "LowerLeg.L": (-48, 0, 0), "UpperArm.R": (0, 0, 8), "UpperArm.L": (0, 0, -8), "Spine": (6, 0, 0)}, (0, 0, 0.038))
    _key_pose(arm_obj, 11, {"UpperLeg.R": (-34, 0, 0), "LowerLeg.R": (-34, 0, 0), "UpperLeg.L": (38, 0, 0), "LowerLeg.L": (-16, 0, 0), "UpperArm.R": (36, 0, 8), "ForeArm.R": (34, 0, 0), "UpperArm.L": (-32, 0, -8), "ForeArm.L": (32, 0, 0), "Spine": (6, 0, 0), "Chest": (6, 0, -6)}, (0, 0, -0.032))
    _key_pose(arm_obj, 16, {"UpperLeg.R": (8, 0, 0), "LowerLeg.R": (-48, 0, 0), "UpperLeg.L": (10, 0, 0), "LowerLeg.L": (-8, 0, 0), "UpperArm.R": (0, 0, 8), "UpperArm.L": (0, 0, -8), "Spine": (6, 0, 0)}, (0, 0, 0.038))
    _key_pose(arm_obj, 20, {"UpperLeg.R": (38, 0, 0), "LowerLeg.R": (-16, 0, 0), "UpperLeg.L": (-34, 0, 0), "LowerLeg.L": (-34, 0, 0), "UpperArm.R": (-32, 0, 8), "ForeArm.R": (32, 0, 0), "UpperArm.L": (36, 0, -8), "ForeArm.L": (34, 0, 0), "Spine": (6, 0, 0), "Chest": (6, 0, 6)}, (0, 0, -0.032))
    _push_action_to_nla(arm_obj, "walk_brisk", 20)

    # 3. turning
    _new_action(arm_obj, "turning")
    _key_pose(arm_obj, 1, {"UpperLeg.R": (12, 0, 0), "LowerLeg.R": (-18, 0, 0), "Chest": (0, 0, 10), "Head": (0, 0, 14), "UpperArm.R": (6, 0, 8), "UpperArm.L": (6, 0, -8)})
    _key_pose(arm_obj, 12, {"UpperLeg.L": (12, 0, 0), "LowerLeg.L": (-18, 0, 0), "Chest": (0, 0, -6), "Head": (0, 0, -8), "UpperArm.R": (6, 0, 8), "UpperArm.L": (6, 0, -8)}, (0, 0, 0.015))
    _key_pose(arm_obj, 24, {"UpperLeg.R": (12, 0, 0), "LowerLeg.R": (-18, 0, 0), "Chest": (0, 0, 10), "Head": (0, 0, 14), "UpperArm.R": (6, 0, 8), "UpperArm.L": (6, 0, -8)})
    _push_action_to_nla(arm_obj, "turning", 24)

    # 4. sitting_lapak (hands resting comfortably on knees/thighs)
    _new_action(arm_obj, "sitting_lapak")
    p_sit = dict(seated_legs)
    p_sit.update({"Spine": (4, 0, 0), "Chest": (2, 0, 0), "UpperArm.R": (28, 0, 18), "ForeArm.R": (38, 0, 12), "UpperArm.L": (28, 0, -18), "ForeArm.L": (38, 0, -12)})
    _key_pose(arm_obj, 1, p_sit, seated_hips)
    p_sit2 = dict(p_sit)
    p_sit2["Chest"] = (4, 0, 0)
    p_sit2["Head"] = (-2, 0, 3)
    _key_pose(arm_obj, 25, p_sit2, seated_hips)
    _key_pose(arm_obj, 50, p_sit, seated_hips)
    _push_action_to_nla(arm_obj, "sitting_lapak", 50)

    # 4B. sit_down & stand_up (real 24-frame natural seated <-> standing transitions with knee bend & hip weight shift!)
    p_stand_base = {"Spine": (2, 0, 0), "Chest": (0, 0, 0), "UpperArm.R": (8, 0, 8), "UpperArm.L": (8, 0, -8)}
    p_mid_crouch = {
        "Spine": (20, 0, 0), "Chest": (12, 0, 0), "Head": (-14, 0, 0),
        "UpperLeg.R": (50, 0, -3), "LowerLeg.R": (-54, 0, 0), "Foot.R": (4, 0, 0),
        "UpperLeg.L": (50, 0, 3), "LowerLeg.L": (-54, 0, 0), "Foot.L": (4, 0, 0),
        "UpperArm.R": (26, 0, 14), "ForeArm.R": (34, 0, 10),
        "UpperArm.L": (26, 0, -14), "ForeArm.L": (34, 0, -10),
    }
    _new_action(arm_obj, "sit_down")
    _key_pose(arm_obj, 1, p_stand_base, (0.0, 0.0, 0.0))
    _key_pose(arm_obj, 11, p_mid_crouch, (0.0, -0.18, -0.02))
    _key_pose(arm_obj, 22, p_sit, seated_hips)
    _push_action_to_nla(arm_obj, "sit_down", 22)

    _new_action(arm_obj, "stand_up")
    _key_pose(arm_obj, 1, p_sit, seated_hips)
    _key_pose(arm_obj, 10, p_mid_crouch, (0.0, -0.18, -0.02))
    _key_pose(arm_obj, 22, p_stand_base, (0.0, 0.0, 0.0))
    _push_action_to_nla(arm_obj, "stand_up", 22)

    # 5. looking_pond
    _new_action(arm_obj, "looking_pond")
    p_look1 = dict(p_sit)
    p_look1["Head"] = (-4, 0, 16)
    p_look2 = dict(p_sit)
    p_look2["Head"] = (-4, 0, -16)
    _key_pose(arm_obj, 1, p_look1, seated_hips)
    _key_pose(arm_obj, 25, p_look2, seated_hips)
    _key_pose(arm_obj, 50, p_look1, seated_hips)
    _push_action_to_nla(arm_obj, "looking_pond", 50)

    # 6. rod_holding (standing ready with spinning rod in both hands)
    _new_action(arm_obj, "rod_holding")
    p_rh = dict(rod_arms_hold)
    p_rh["Chest"] = (3, 0, -3)
    _key_pose(arm_obj, 1, p_rh)
    p_rh2 = dict(p_rh)
    p_rh2["Chest"] = (5, 0, -3)
    _key_pose(arm_obj, 20, p_rh2, (0, 0, 0.01))
    _key_pose(arm_obj, 40, p_rh)
    _push_action_to_nla(arm_obj, "rod_holding", 40)

    # 7. casting_prepare (seated coil & overhead two-handed backcast load)
    _new_action(arm_obj, "casting_prepare")
    p_cp0 = dict(seated_legs)
    p_cp0.update(rod_arms_hold)
    _key_pose(arm_obj, 1, p_cp0, seated_hips)
    p_cp1 = dict(seated_legs)
    p_cp1.update({
        "Spine": (-8, 0, -8),
        "Chest": (-12, 0, -10),
        "Head": (8, 0, 8),
        "Shoulder.R": (-6, 0, 12),
        "UpperArm.R": (86, 0, 20),
        "ForeArm.R": (44, -8, 12),
        "Hand.R": (-24, 6, -28),
        "FingerGrip.R": (0, 0, 44),
        "Thumb.R": (0, 0, -26),
        "Shoulder.L": (-6, 0, -10),
        "UpperArm.L": (84, 0, -26),
        "ForeArm.L": (46, 10, -18),
        "FingerGrip.L": (0, 0, -40),
        "Thumb.L": (0, 0, 24),
    })
    # Load the rod through the torso first, then fold the elbow.
    load_pose = dict(p_cp0)
    load_pose.update({"Spine": (-4, 0, -6), "Chest": (-7, 0, -8),
                      "UpperArm.R": (57, 0, 22), "ForeArm.R": (48, -8, 12),
                      "UpperArm.L": (46, 0, -36), "ForeArm.L": (51, 10, -24)})
    _key_pose(arm_obj, 7, load_pose, seated_hips)
    _key_pose(arm_obj, 14, p_cp1, seated_hips)
    _key_pose(arm_obj, 22, p_cp1, seated_hips)
    _push_action_to_nla(arm_obj, "casting_prepare", 22)

    # 8. casting_release (explosive forward cast whip & follow-through over pond)
    _new_action(arm_obj, "casting_release")
    _key_pose(arm_obj, 1, p_cp1, seated_hips)
    p_cr_mid = dict(seated_legs)
    p_cr_mid.update({
        "Spine": (10, 0, 4),
        "Chest": (14, 0, 5),
        "Head": (-8, 0, -4),
        "Shoulder.R": (8, 0, 6),
        "UpperArm.R": (52, 0, 22),
        "ForeArm.R": (18, -6, 12),
        "Hand.R": (8, 6, -32),
        "FingerGrip.R": (0, 0, 40),
        "Thumb.R": (0, 0, -22),
        "Shoulder.L": (6, 0, -6),
        "UpperArm.L": (50, 0, -28),
        "ForeArm.L": (22, 8, -18),
        "FingerGrip.L": (0, 0, -34),
        "Thumb.L": (0, 0, 20),
    })
    release_pose = dict(p_cp1)
    release_pose.update({"Spine": (1, 0, -2), "Chest": (4, 0, 0),
                         "UpperArm.R": (75, 0, 21), "ForeArm.R": (52, -8, 12),
                         "UpperArm.L": (70, 0, -28), "ForeArm.L": (50, 10, -18)})
    _key_pose(arm_obj, 4, release_pose, seated_hips)
    _key_pose(arm_obj, 8, p_cr_mid, seated_hips)
    p_cr_end = dict(seated_legs)
    p_cr_end.update(rod_arms_hold)
    p_cr_end["Spine"] = (5, 0, 0)
    _key_pose(arm_obj, 22, p_cr_end, seated_hips)
    _push_action_to_nla(arm_obj, "casting_release", 22)

    # 9. waiting_bite (seated attentive two-handed rod hold pointing out over pond)
    _new_action(arm_obj, "waiting_bite")
    p_wb = dict(seated_legs)
    p_wb.update(rod_arms_hold)
    p_wb["Spine"] = (4, 0, 0)
    _key_pose(arm_obj, 1, p_wb, seated_hips)
    p_wb2 = dict(p_wb)
    p_wb2["Head"] = (2, 0, 4)
    p_wb2["UpperArm.R"] = (48, 0, 24)
    _key_pose(arm_obj, 24, p_wb2, seated_hips)
    _key_pose(arm_obj, 48, p_wb, seated_hips)
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    hr_w = arm_obj.pose.bones["Hand.R"].head
    hl_w = arm_obj.pose.bones["Hand.L"].head
    rgh_w = arm_obj.pose.bones["RodGrip"].head
    rgt_w = arm_obj.pose.bones["RodGrip"].tail
    print(f"[RIG_VERIFY waiting_bite] Hips={tuple(round(v,3) for v in arm_obj.pose.bones['Hips'].head)} Hand.R={tuple(round(v,3) for v in hr_w)} Hand.L={tuple(round(v,3) for v in hl_w)} RodDir={tuple(round(v,3) for v in (rgt_w-rgh_w).normalized())}")
    _push_action_to_nla(arm_obj, "waiting_bite", 48)

    # 10. bobber_observation (leaning forward watching nibbles/ripples)
    _new_action(arm_obj, "bobber_observation")
    p_bo = dict(p_wb)
    p_bo["Spine"] = (10, 0, 0)
    p_bo["Chest"] = (8, 0, 0)
    p_bo["Head"] = (-10, 0, 0)
    _key_pose(arm_obj, 1, p_bo, seated_hips)
    p_bo2 = dict(p_bo)
    p_bo2["Head"] = (-12, 0, -5)
    _key_pose(arm_obj, 15, p_bo2, seated_hips)
    _key_pose(arm_obj, 30, p_bo, seated_hips)
    _push_action_to_nla(arm_obj, "bobber_observation", 30)

    # 11. hook_setting (explosive upward strike sweep with anticipation & athletic pull-back - SENTAK KAIL!)
    _new_action(arm_obj, "hook_setting")
    p_hs_ant = dict(p_bo)
    p_hs_ant["Spine"] = (15, 0, 3)
    p_hs_ant["UpperArm.R"] = (38, 0, 24)
    p_hs_peak = dict(seated_legs)
    p_hs_peak.update({
        "Spine": (-16, 0, -8),
        "Chest": (-18, 0, -10),
        "Head": (12, 0, 7),
        "Shoulder.R": (-8, 0, 12),
        "UpperArm.R": (88, 0, 18),
        "ForeArm.R": (26, -8, 12),
        "Hand.R": (-24, 6, -30),
        "FingerGrip.R": (0, 0, 48),
        "Thumb.R": (0, 0, -28),
        "Shoulder.L": (-8, 0, -12),
        "UpperArm.L": (84, 0, -24),
        "ForeArm.L": (32, 10, -18),
        "FingerGrip.L": (0, 0, -44),
        "Thumb.L": (0, 0, 24),
    })
    p_hs = p_hs_peak
    p_hs_settle = dict(p_hs_peak)
    p_hs_settle["Spine"] = (-10, 0, -5)
    p_hs_settle["Chest"] = (-12, 0, -6)
    p_hs_settle["UpperArm.R"] = (74, 0, 21)
    p_hs_settle["UpperArm.L"] = (70, 0, -27)
    _key_pose(arm_obj, 1, p_bo, seated_hips)
    _key_pose(arm_obj, 3, p_hs_ant, seated_hips)
    _key_pose(arm_obj, 8, p_hs_peak, seated_hips)
    _key_pose(arm_obj, 13, p_hs_settle, seated_hips)
    _key_pose(arm_obj, 18, p_hs_settle, seated_hips)
    _push_action_to_nla(arm_obj, "hook_setting", 18)

    # 12. fish_fight (warm, intense two-handed rhythmic tug-of-war rod pumping & torso bracing against live fish!)
    _new_action(arm_obj, "fish_fight")
    p_ff1 = dict(seated_legs)
    p_ff1.update({
        "Spine": (-12, 0, -7),
        "Chest": (-14, 0, -8),
        "Head": (8, 0, 5),
        "Shoulder.R": (-6, 0, 10),
        "UpperArm.R": (70, 0, 20),
        "ForeArm.R": (32, -8, 14),
        "Hand.R": (-16, 6, -32),
        "FingerGrip.R": (0, 0, 48),
        "Thumb.R": (0, 0, -28),
        "Shoulder.L": (-6, 0, -10),
        "UpperArm.L": (68, 0, -26),
        "ForeArm.L": (36, 10, -20),
        "FingerGrip.L": (0, 0, -46),
        "Thumb.L": (0, 0, 26),
    })
    p_ff_mid = dict(seated_legs)
    p_ff_mid.update({
        "Spine": (-2, 0, 3),
        "Chest": (-3, 0, 4),
        "Head": (-2, 0, -4),
        "Shoulder.R": (2, 0, 6),
        "UpperArm.R": (58, 0, 25),
        "ForeArm.R": (36, -6, 15),
        "Hand.R": (-10, 6, -33),
        "FingerGrip.R": (0, 0, 46),
        "Thumb.R": (0, 0, -26),
        "Shoulder.L": (2, 0, -6),
        "UpperArm.L": (54, 0, -33),
        "ForeArm.L": (42, 11, -20),
        "FingerGrip.L": (0, 0, -44),
        "Thumb.L": (0, 0, 24),
    })
    p_ff2 = dict(seated_legs)
    p_ff2.update({
        "Spine": (8, 0, 4),
        "Chest": (7, 0, 2),
        "Head": (-6, 0, 3),
        "Shoulder.R": (4, 0, 6),
        "UpperArm.R": (46, 0, 24),
        "ForeArm.R": (32, -8, 14),
        "Hand.R": (-6, 6, -34),
        "FingerGrip.R": (0, 0, 44),
        "Thumb.R": (0, 0, -26),
        "Shoulder.L": (4, 0, -6),
        "UpperArm.L": (42, 0, -38),
        "ForeArm.L": (44, 12, -20),
        "FingerGrip.L": (0, 0, -44),
        "Thumb.L": (0, 0, 24),
    })
    _key_pose(arm_obj, 1, p_ff1, seated_hips)
    _key_pose(arm_obj, 8, p_ff_mid, seated_hips)
    _key_pose(arm_obj, 15, p_ff2, seated_hips)
    _key_pose(arm_obj, 22, p_ff_mid, seated_hips)
    _key_pose(arm_obj, 28, p_ff1, seated_hips)
    # Diagnostic verification in Blender pose space before pushing to NLA
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    hr = arm_obj.pose.bones["Hand.R"].head
    hl = arm_obj.pose.bones["Hand.L"].head
    rg_h = arm_obj.pose.bones["RodGrip"].head
    rg_t = arm_obj.pose.bones["RodGrip"].tail
    print(f"[RIG_VERIFY fish_fight f1] Hand.R={tuple(round(v,3) for v in hr)} Hand.L={tuple(round(v,3) for v in hl)} dist={round((hr-hl).length,3)}m RodDir={tuple(round(v,3) for v in (rg_t-rg_h).normalized())}")
    _push_action_to_nla(arm_obj, "fish_fight", 28)

    # 12B. rod_pump_lift (high powerful rod lift to pry Babon Lele out of bottom mud!)
    _new_action(arm_obj, "rod_pump_lift")
    p_pump1 = dict(seated_legs)
    p_pump1.update({
        "Spine": (-13, 0, -4),
        "Chest": (-15, 0, -6),
        "Head": (10, 0, 4),
        "UpperArm.R": (82, 0, 20),
        "ForeArm.R": (32, -8, 12),
        "Hand.R": (-18, 6, -30),
        "UpperArm.L": (80, 0, -25),
        "ForeArm.L": (36, 10, -18),
    })
    p_pump2 = dict(p_pump1)
    p_pump2["Spine"] = (-10, 0, -2)
    p_pump2["UpperArm.R"] = (77, 0, 21)
    p_pump2["UpperArm.L"] = (75, 0, -26)
    _key_pose(arm_obj, 1, p_pump1, seated_hips)
    _key_pose(arm_obj, 10, p_pump2, seated_hips)
    _key_pose(arm_obj, 20, p_pump1, seated_hips)
    _push_action_to_nla(arm_obj, "rod_pump_lift", 20)

    # 12C. line_pay_out (Ulur Senar: braced rod stance with left hand feathering off crank while drag screams!)
    _new_action(arm_obj, "line_pay_out")
    p_ulur1 = dict(seated_legs)
    p_ulur1.update({
        "Spine": (-6, 0, -3),
        "Chest": (-8, 0, -4),
        "Head": (4, 0, 3),
        "UpperArm.R": (62, 0, 22),
        "ForeArm.R": (35, -8, 14),
        "Hand.R": (-12, 6, -32),
        "UpperArm.L": (48, 0, -22),
        "ForeArm.L": (28, 6, -12),
        "Hand.L": (-10, 0, 12),
    })
    p_ulur2 = dict(p_ulur1)
    p_ulur2["UpperArm.R"] = (65, 0, 23)
    p_ulur2["Chest"] = (-10, 0, -2)
    _key_pose(arm_obj, 1, p_ulur1, seated_hips)
    _key_pose(arm_obj, 9, p_ulur2, seated_hips)
    _key_pose(arm_obj, 18, p_ulur1, seated_hips)
    _push_action_to_nla(arm_obj, "line_pay_out", 18)

    # 13. reeling (left hand cranks spinning reel in fast loop while right braces rod)
    _new_action(arm_obj, "reeling")
    p_rl1 = dict(p_ff2)
    p_rl1["ForeArm.L"] = (48, 18, -24)
    p_rl2 = dict(p_ff2)
    p_rl2["ForeArm.L"] = (32, 8, -18)
    _key_pose(arm_obj, 1, p_rl1, seated_hips)
    _key_pose(arm_obj, 5, {**p_rl1,"ForeArm.L":(42,22,-16),"Hand.L":(8,0,18)}, seated_hips)
    _key_pose(arm_obj, 8, p_rl2, seated_hips)
    _key_pose(arm_obj, 12, {**p_rl2,"ForeArm.L":(40,3,-26),"Hand.L":(-9,0,23)}, seated_hips)
    _key_pose(arm_obj, 16, p_rl1, seated_hips)
    _push_action_to_nla(arm_obj, "reeling", 16)

    # 14. rod_bending_heavy (dramatic deep two-handed lean-back bracing against monster Babon run!)
    _new_action(arm_obj, "rod_bending_heavy")
    p_rb1 = dict(p_ff1)
    p_rb1["Spine"] = (-16, 0, -8)
    p_rb1["Chest"] = (-16, 0, -9)
    p_rb1["UpperArm.R"] = (74, 0, 22)
    p_rb1["UpperArm.L"] = (72, 0, -28)
    p_rb2 = dict(p_rb1)
    p_rb2["Chest"] = (-12, 0, -4)
    p_rb2["Head"] = (8, 0, 5)
    _key_pose(arm_obj, 1, p_rb1, seated_hips)
    _key_pose(arm_obj, 10, p_rb2, seated_hips)
    _key_pose(arm_obj, 20, p_rb1, seated_hips)
    _push_action_to_nla(arm_obj, "rod_bending_heavy", 20)

    # 15. landing_net_use (right arm lifts rod high while left arm reaches serokan net forward!)
    _new_action(arm_obj, "landing_net_use")
    p_ln = dict(seated_legs)
    p_ln.update({
        "Spine": (12, 0, 8),
        "Chest": (10, 0, 10),
        "UpperArm.R": (80, 0, 14),
        "ForeArm.R": (28, -6, 10),
        "Hand.R": (-14, 4, -22),
        "UpperArm.L": (68, 0, -10),
        "ForeArm.L": (14, 0, -6),
    })
    _key_pose(arm_obj, 1, p_ff2, seated_hips)
    _key_pose(arm_obj, 12, p_ln, seated_hips)
    _key_pose(arm_obj, 24, p_ln, seated_hips)
    _push_action_to_nla(arm_obj, "landing_net_use", 24)

    # 16. fish_landing (lifting netted fish up onto lapak)
    _new_action(arm_obj, "fish_landing")
    p_fl = dict(seated_legs)
    p_fl.update({
        "Spine": (-4, 0, -3),
        "Chest": (-6, 0, -3),
        "UpperArm.R": (66, 0, 20),
        "ForeArm.R": (36, -8, 12),
        "UpperArm.L": (72, 0, -18),
        "ForeArm.L": (38, 8, -14),
    })
    _key_pose(arm_obj, 1, p_ln, seated_hips)
    _key_pose(arm_obj, 14, p_fl, seated_hips)
    _key_pose(arm_obj, 24, p_fl, seated_hips)
    _push_action_to_nla(arm_obj, "fish_landing", 24)

    lift = {**p_wb, "Chest":(-4,0,7), "UpperArm.R":(64,0,18), "ForeArm.R":(44,-7,16), "Head":(9,0,8)}
    pinch = {**p_wb, "Spine":(9,0,4), "Head":(22,0,-6), "Chest":(8,0,4),
             "UpperArm.R":(37,0,22), "ForeArm.R":(63,-7,14),
             "UpperArm.L":(42,0,-31), "ForeArm.L":(64,8,-22), "Hand.L":(16,0,14)}
    check = {**pinch, "Head":(15,0,-9), "ForeArm.L":(56,16,-18), "Hand.L":(-8,5,20)}
    slump = {**p_ff2, "Spine":(11,0,3), "Chest":(7,0,3), "Head":(14,0,-7),
             "UpperArm.R":(35,0,22), "ForeArm.R":(45,-8,15)}
    for name, keys in {
        "bait_change": [(1,p_wb),(9,lift),(19,pinch),(24,check),(29,pinch),(38,p_wb)],
        "retrieve_line": [(1,p_wb),(7,lift),(12,p_rl1),(17,p_rl2),(22,p_rl1),(31,lift),(37,p_wb)],
        "lost_fish": [(1,p_ff1),(4,p_hs),(13,slump),(20,{**slump,"Head":(12,0,8)}),(31,p_wb)],
        "missed_bite": [(1,p_bo),(7,check),(15,slump),(23,p_wb)]
    }.items():
        _new_action(arm_obj, name)
        for frame, pose in keys:
            _key_pose(arm_obj, frame, pose, seated_hips)
        _push_action_to_nla(arm_obj, name, keys[-1][0])

    # Keep the upper body mechanics, plant the feet in front of the chair.
    for track in list(arm_obj.animation_data.nla_tracks):
        if track.name in {"idle_standing","walking","turning","sitting_lapak","sit_down","stand_up","rod_holding"}:
            continue
        act = track.strips[0].action.copy()
        act.name = "stand_" + track.name
        legs = {"UpperLeg.R":(5,0,-9), "LowerLeg.R":(-14,0,0), "Foot.R":(9,0,0),
                "UpperLeg.L":(17,0,8), "LowerLeg.L":(-14,0,0), "Foot.L":(-3,0,0)}
        for curve in act.fcurves:
            bone = curve.data_path.split('"')[1]
            if bone == "Hips" and curve.data_path.endswith("location"):
                value = (0,.045,.36)[curve.array_index]
            elif bone in legs:
                value = math.radians(legs[bone][curve.array_index])
            else:
                continue
            for key in curve.keyframe_points:
                key.co.y = key.handle_left.y = key.handle_right.y = value
            curve.update()
        variant = arm_obj.animation_data.nla_tracks.new()
        variant.name = act.name
        variant.strips.new(act.name,1,act)

    # 17. catch_celebration (pumping both arms high in victory!)
    _new_action(arm_obj, "catch_celebration")
    p_cc1 = {"Spine": (-6, 0, 0), "Chest": (-8, 0, 0), "UpperArm.R": (138, 0, 10), "ForeArm.R": (24, 0, 8), "UpperArm.L": (138, 0, -10), "ForeArm.L": (24, 0, -8)}
    p_cc2 = {"Spine": (-2, 0, 0), "Chest": (-4, 0, 0), "UpperArm.R": (112, 0, 14), "ForeArm.R": (46, 0, 12), "UpperArm.L": (112, 0, -14), "ForeArm.L": (46, 0, -12)}
    _key_pose(arm_obj, 1, p_cc1)
    _key_pose(arm_obj, 10, p_cc2, (0, 0, 0.04))
    _key_pose(arm_obj, 20, p_cc1)
    _push_action_to_nla(arm_obj, "catch_celebration", 20)

    # 18-23. 6 Dedicated Skeletal Emote Clips (wave, cheer, sigh, trophy, laugh, thumbs)
    _new_action(arm_obj, "emote_wave")
    w1 = {"Spine": (-2, 0, -4), "Head": (-4, 0, 8), "UpperArm.L": (122, 0, -28), "ForeArm.L": (54, 0, -22), "Hand.L": (0, 0, -18)}
    w2 = {"Spine": (-2, 0, 2), "Head": (-2, 0, 4), "UpperArm.L": (126, 0, -14), "ForeArm.L": (34, 0, 16), "Hand.L": (0, 0, 22)}
    _key_pose(arm_obj, 1, w1)
    _key_pose(arm_obj, 8, w2)
    _key_pose(arm_obj, 16, w1)
    _key_pose(arm_obj, 24, w2)
    _push_action_to_nla(arm_obj, "emote_wave", 24)

    _new_action(arm_obj, "emote_cheer")
    _key_pose(arm_obj, 1, p_cc1)
    _key_pose(arm_obj, 9, p_cc2, (0, 0, 0.05))
    _key_pose(arm_obj, 18, p_cc1)
    _push_action_to_nla(arm_obj, "emote_cheer", 18)

    _new_action(arm_obj, "emote_sigh")
    sg1 = {"Spine": (10, 0, 0), "Chest": (8, 0, 0), "Head": (18, 0, -8), "UpperArm.L": (34, 0, -18), "ForeArm.L": (64, 0, -12), "UpperArm.R": (22, 0, 10), "ForeArm.R": (28, 0, 6)}
    sg2 = {"Spine": (14, 0, 0), "Chest": (10, 0, 0), "Head": (22, 0, 10), "UpperArm.L": (28, 0, -12), "ForeArm.L": (42, 0, -8), "UpperArm.R": (16, 0, 8), "ForeArm.R": (20, 0, 4)}
    _key_pose(arm_obj, 1, sg1)
    _key_pose(arm_obj, 14, sg2)
    _key_pose(arm_obj, 26, sg1)
    _push_action_to_nla(arm_obj, "emote_sigh", 26)

    _new_action(arm_obj, "emote_trophy")
    tr1 = {"Spine": (-8, 0, 0), "Chest": (-10, 0, 0), "Head": (-10, 0, 0), "UpperArm.R": (148, 0, 16), "ForeArm.R": (18, 0, 10), "UpperArm.L": (148, 0, -16), "ForeArm.L": (18, 0, -10)}
    tr2 = {"Spine": (-6, 0, 4), "Chest": (-8, 0, 4), "Head": (-8, 0, -4), "UpperArm.R": (154, 0, 12), "ForeArm.R": (14, 0, 8), "UpperArm.L": (154, 0, -12), "ForeArm.L": (14, 0, -8)}
    _key_pose(arm_obj, 1, tr1)
    _key_pose(arm_obj, 12, tr2, (0, 0, 0.03))
    _key_pose(arm_obj, 24, tr1)
    _push_action_to_nla(arm_obj, "emote_trophy", 24)

    _new_action(arm_obj, "emote_laugh")
    lg1 = {"Spine": (-8, 0, 0), "Chest": (-10, 0, 0), "Head": (-14, 0, 6), "UpperArm.L": (42, 0, -18), "ForeArm.L": (78, 0, -24), "UpperArm.R": (36, 0, 16), "ForeArm.R": (72, 0, 22)}
    lg2 = {"Spine": (4, 0, 0), "Chest": (6, 0, 0), "Head": (-4, 0, -6), "UpperArm.L": (48, 0, -14), "ForeArm.L": (86, 0, -20), "UpperArm.R": (42, 0, 14), "ForeArm.R": (80, 0, 18)}
    _key_pose(arm_obj, 1, lg1)
    _key_pose(arm_obj, 6, lg2)
    _key_pose(arm_obj, 12, lg1)
    _key_pose(arm_obj, 18, lg2)
    _push_action_to_nla(arm_obj, "emote_laugh", 18)

    _new_action(arm_obj, "emote_thumbs")
    th1 = {"Spine": (-2, 0, -6), "Head": (-2, 0, 6), "UpperArm.L": (72, 0, -12), "ForeArm.L": (64, 0, 10), "Hand.L": (-14, 0, 0)}
    th2 = {"Spine": (-4, 0, -4), "Head": (4, 0, 4), "UpperArm.L": (82, 0, -8), "ForeArm.L": (56, 0, 8), "Hand.L": (-20, 0, 0)}
    _key_pose(arm_obj, 1, th1)
    _key_pose(arm_obj, 10, th2)
    _key_pose(arm_obj, 20, th1)
    _push_action_to_nla(arm_obj, "emote_thumbs", 20)

    # 25-26. Living Venue NPC Clips (Warung Kopi sipping & Spectator clapping on Babon catch)
    _new_action(arm_obj, "npc_warung_sip")
    sp1 = {"Spine": (2, 0, 0), "Head": (4, 0, 6), "UpperArm.R": (44, 0, 12), "ForeArm.R": (74, 0, 18), "UpperArm.L": (18, 0, -10), "ForeArm.L": (34, 0, -6)}
    sp2 = {"Spine": (-2, 0, 0), "Head": (-8, 0, 2), "UpperArm.R": (78, 0, -8), "ForeArm.R": (102, 0, 22), "UpperArm.L": (18, 0, -10), "ForeArm.L": (34, 0, -6)}
    _key_pose(arm_obj, 1, sp1)
    _key_pose(arm_obj, 18, sp2)
    _key_pose(arm_obj, 30, sp2)
    _key_pose(arm_obj, 46, sp1)
    _push_action_to_nla(arm_obj, "npc_warung_sip", 46)

    _new_action(arm_obj, "npc_spectator_clap")
    cl1 = {"Spine": (-3, 0, 0), "Head": (-4, 0, 4), "UpperArm.R": (62, 0, -24), "ForeArm.R": (78, 0, 32), "UpperArm.L": (62, 0, 24), "ForeArm.L": (78, 0, -32)}
    cl2 = {"Spine": (-1, 0, 0), "Head": (-2, 0, -4), "UpperArm.R": (56, 0, -8), "ForeArm.R": (66, 0, 14), "UpperArm.L": (56, 0, 8), "ForeArm.L": (66, 0, -14)}
    _key_pose(arm_obj, 1, cl1)
    _key_pose(arm_obj, 6, cl2)
    _key_pose(arm_obj, 12, cl1)
    _key_pose(arm_obj, 18, cl2)
    _push_action_to_nla(arm_obj, "npc_spectator_clap", 18)


# ==============================================================================
# 2. FLEXIBLE 5-BONE SPINNING ROD + ANIMATED MECHANICAL REEL (CRANK, ROTOR, SPOOL) + CERAMIC GUIDES
# ==============================================================================
def build_fishing_rod_spinning():
    reset_scene()

    mat_eva = make_mat("Mat_EVAGrip", (0.10, 0.105, 0.12), roughness=0.82)
    mat_carbon = make_mat("Mat_CarbonBlank", (0.11, 0.13, 0.15), roughness=0.26, metallic=0.42)
    mat_gold = make_mat("Mat_AnodizedGold", (0.90, 0.69, 0.18), roughness=0.22, metallic=0.92)
    mat_chrome = make_mat("Mat_ChromeSteel", (0.84, 0.87, 0.90), roughness=0.18, metallic=0.94)
    mat_tip = make_mat("Mat_HiVisRodTip", (0.98, 0.30, 0.12), roughness=0.34)
    mat_gunmetal = make_mat("Mat_ReelGunmetal", (0.16, 0.18, 0.22), roughness=0.24, metallic=0.82)
    mat_ceramic = make_mat("Mat_CeramicSiC", (0.04, 0.045, 0.055), roughness=0.10, metallic=0.30)
    mat_braid = make_mat("Mat_SpoolBraid", (0.20, 0.64, 0.56), roughness=0.42, metallic=0.12)
    mats = [mat_eva, mat_carbon, mat_gold, mat_chrome, mat_tip, mat_gunmetal, mat_ceramic, mat_braid]

    # Rod extends along -Y (so in Godot +Z forward from grip origin (0,0,0) to tip at 2.15m!)
    arm_data = bpy.data.armatures.new("RodArmature")
    arm_obj = bpy.data.objects.new("SpinningRodRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    stops = [0.0, -0.45, -0.95, -1.45, -1.85, -2.15]
    bnames = ["RodBase", "RodSeg1", "RodSeg2", "RodSeg3", "RodTip"]
    for i, bn in enumerate(bnames):
        b = eb.new(bn)
        b.head = Vector((0.0, stops[i], 0.0))
        b.tail = Vector((0.0, stops[i + 1], 0.0))
        if i > 0:
            b.parent = eb[bnames[i - 1]]
            b.use_connect = True

    # Individually animated spinning reel mechanism bones (Crank, Rotor + Bail, Oscillating Spool)
    crank = eb.new("ReelCrank")
    crank.head = Vector((0.022, 0.005, -0.075))
    crank.tail = Vector((0.072, 0.005, -0.075))
    crank.parent = eb["RodBase"]

    rotor = eb.new("ReelRotor")
    rotor.head = Vector((0.0, -0.026, -0.073))
    rotor.tail = Vector((0.0, -0.078, -0.070))
    rotor.parent = eb["RodBase"]

    # Dedicated hinged Bail Wire bone (flips open during cast, snaps shut on retrieve!)
    bail = eb.new("ReelBail")
    bail.head = Vector((0.0, -0.090, -0.069))
    bail.tail = Vector((0.0, -0.098, -0.032))
    bail.parent = eb["ReelRotor"]

    spool = eb.new("ReelSpool")
    spool.head = Vector((0.0, -0.044, -0.072))
    spool.tail = Vector((0.0, -0.106, -0.068))
    spool.parent = eb["RodBase"]
    bpy.ops.object.mode_set(mode="OBJECT")

    bm = bmesh.new()
    vgroups = {}

    def rec(bn, verts):
        vgroups.setdefault(bn, []).extend(verts)

    # Rear butt cap + Sculpted split EVA grip + Gold winding checks + Screw-down Reel Seat + Tapered Foregrip
    rec("RodBase", add_part_Limb(bm, (0, 0.36, 0), (0, 0.335, 0), 0.020, 0.021, segments=14, mat_idx=2))
    rec("RodBase", add_part_Limb(bm, (0, 0.335, 0), (0, 0.16, 0), 0.0195, 0.0155, segments=14, mat_idx=0))
    rec("RodBase", add_part_Limb(bm, (0, 0.16, 0), (0, 0.055, 0), 0.011, 0.011, segments=12, mat_idx=1))
    rec("RodBase", add_part_Limb(bm, (0, 0.06, 0), (0, 0.045, 0), 0.0175, 0.0185, segments=14, mat_idx=2))
    rec("RodBase", add_part_Limb(bm, (0, 0.045, 0), (0, -0.095, 0), 0.018, 0.0175, segments=14, mat_idx=5))
    rec("RodBase", add_part_Limb(bm, (0, -0.095, 0), (0, -0.112, 0), 0.0185, 0.0175, segments=14, mat_idx=2))
    rec("RodBase", add_part_Limb(bm, (0, -0.112, 0), (0, -0.265, 0), 0.017, 0.0125, segments=14, mat_idx=0))

    # Machined Spinning Reel Foot, Gear Body & Rear Drag Shield (on RodBase)
    rec("RodBase", add_part_Limb(bm, (0, -0.004, -0.012), (0, -0.008, -0.056), 0.009, 0.010, segments=10, mat_idx=5))
    rec("RodBase", add_part_sphere(bm, (0, 0.012, -0.075), (0.024, 0.044, 0.026), segments=14, ring_count=10, mat_idx=5))
    rec("RodBase", add_part_Limb(bm, (0, 0.048, -0.076), (0, 0.058, -0.076), 0.016, 0.011, segments=12, mat_idx=2))

    # Individually Animated Rotor Cup + Twin Arms + Stainless Bail Wire + Gold Line Roller (on ReelRotor)
    rec("ReelRotor", add_part_Limb(bm, (0, -0.022, -0.073), (0, -0.042, -0.072), 0.032, 0.035, segments=18, mat_idx=5))
    for rx in (-0.034, 0.034):
        rec("ReelRotor", add_part_Limb(bm, (rx * 0.90, -0.036, -0.072), (rx, -0.088, -0.069), 0.0065, 0.0055, segments=8, mat_idx=5))
        rec("ReelRotor", add_part_sphere(bm, (rx, -0.090, -0.069), (0.007, 0.008, 0.008), segments=8, ring_count=6, mat_idx=2))
    # Arched Stainless Bail Wire over top of spool
    bail_pts = [
        (-0.034, -0.090, -0.069),
        (-0.028, -0.096, -0.040),
        (0.0,    -0.098, -0.032),
        (0.028,  -0.096, -0.040),
        (0.034,  -0.090, -0.069),
    ]
    for bi in range(len(bail_pts) - 1):
        rec("ReelBail", add_part_Limb(bm, bail_pts[bi], bail_pts[bi + 1], 0.0024, 0.0024, segments=8, mat_idx=3))

    # Individually Animated Ported Spool + Braided Line Core + Chrome Lip + Front Drag Knob (on ReelSpool)
    rec("ReelSpool", add_part_Limb(bm, (0, -0.038, -0.072), (0, -0.048, -0.0715), 0.029, 0.028, segments=18, mat_idx=2))
    rec("ReelSpool", add_part_Limb(bm, (0, -0.048, -0.0715), (0, -0.092, -0.0685), 0.0265, 0.0255, segments=18, mat_idx=7))
    rec("ReelSpool", add_part_Limb(bm, (0, -0.092, -0.0685), (0, -0.104, -0.0675), 0.0295, 0.0245, segments=18, mat_idx=3))
    rec("ReelSpool", add_part_Limb(bm, (0, -0.104, -0.0675), (0, -0.114, -0.067), 0.015, 0.012, segments=12, mat_idx=5))

    # Individually Animated Machined Crank Arm + EVA Power Knob (on ReelCrank)
    rec("ReelCrank", add_part_Limb(bm, (0.022, 0.005, -0.075), (0.044, 0.008, -0.082), 0.006, 0.005, segments=8, mat_idx=3))
    rec("ReelCrank", add_part_Limb(bm, (0.044, 0.008, -0.082), (0.066, 0.015, -0.098), 0.0055, 0.0045, segments=8, mat_idx=2))
    rec("ReelCrank", add_part_Limb(bm, (0.064, 0.015, -0.098), (0.082, 0.016, -0.102), 0.0115, 0.0125, segments=12, mat_idx=0))
    rec("ReelCrank", add_part_Limb(bm, (0.082, 0.016, -0.102), (0.086, 0.016, -0.103), 0.010, 0.008, segments=10, mat_idx=2))

    # Tapered Carbon Blank Segments + Gold Thread Wraps + 6 Double-Footed Ceramic SiC Line Guides
    radii = [0.0112, 0.0086, 0.0064, 0.0044, 0.0028, 0.0016]
    guide_ys = [-0.42, -0.82, -1.18, -1.52, -1.84, -2.13]
    guide_rs = [0.018, 0.0135, 0.0105, 0.0082, 0.0062, 0.0050]
    guide_bones = ["RodBase", "RodSeg1", "RodSeg2", "RodSeg3", "RodSeg3", "RodTip"]

    for i, bn in enumerate(bnames):
        mat_i = 4 if i == len(bnames) - 1 else 1
        rec(bn, add_part_Limb(bm, (0, stops[i] if i > 0 else -0.265, 0), (0, stops[i + 1], 0), radii[i], radii[i + 1], segments=12, mat_idx=mat_i))
        rec(bn, add_part_Limb(bm, (0, stops[i + 1] + 0.022, 0), (0, stops[i + 1], 0), radii[i + 1] * 1.22, radii[i + 1] * 1.22, segments=12, mat_idx=2))

    for gy, gr, gbn in zip(guide_ys, guide_rs, guide_bones):
        # Twin angled stainless guide legs + TRUE HOLLOW open stainless outer ring + hollow dark SiC ceramic inner ring!
        ring_center = (0.0, gy - 0.010, -gr - 0.009)
        rec(gbn, add_part_Limb(bm, (0.0, gy + 0.016, -0.003), (0.0, gy - 0.008, -gr - 0.005), 0.0018, 0.0015, segments=6, mat_idx=3))
        rec(gbn, add_part_Limb(bm, (0.0, gy - 0.022, -0.003), (0.0, gy - 0.012, -gr - 0.005), 0.0016, 0.0014, segments=6, mat_idx=3))
        rec(gbn, add_part_torus(bm, ring_center, major_r=gr, minor_r=max(0.0014, gr * 0.14), axis=(0.0, 1.0, 0.0), major_segs=18, minor_segs=8, mat_idx=3))
        rec(gbn, add_part_torus(bm, ring_center, major_r=gr * 0.84, minor_r=max(0.0010, gr * 0.10), axis=(0.0, 1.0, 0.0), major_segs=16, minor_segs=6, mat_idx=6))

    ensure_box_uvs(bm, "UVMap", scale=4.0)
    bm.verts.ensure_lookup_table()
    idx_map = {bn: [v.index for v in vl] for bn, vl in vgroups.items()}
    rod_mesh = finalize_mesh("SpinningRodMesh", bm, mats)
    for bn, idxs in idx_map.items():
        vg = rod_mesh.vertex_groups.new(name=bn)
        vg.add(idxs, 1.0, "REPLACE")

    rod_mesh.parent = arm_obj
    mod = rod_mesh.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    save_blend("tackle/fishing_rod_spinning.blend")
    export_glb("fishing_rod_spinning.glb", animations=True)


# ==============================================================================
# 3. GALATAMA BOBBER (PELAMPUNG) & HANDHELD LANDING NET (SEROKAN)
# ==============================================================================
def build_bobber_and_hand_net():
    # 3A. Bobber
    reset_scene()
    m_brass = make_mat("Mat_Brass", (0.78, 0.62, 0.20), roughness=0.35, metallic=0.85)
    m_balsa_dk = make_mat("Mat_BalsaGreen", (0.10, 0.30, 0.20), roughness=0.45)
    m_white = make_mat("Mat_FloatWhite", (0.96, 0.97, 0.96), roughness=0.35)
    m_neon = make_mat("Mat_NeonTip", (1.0, 0.22, 0.06), roughness=0.25, emission=(1.0, 0.24, 0.05, 1.35))

    bm = bmesh.new()
    add_part_Limb(bm, (0, 0, -0.14), (0, 0, -0.04), 0.006, 0.012, segments=10, mat_idx=0)
    add_part_sphere(bm, (0, 0, 0.03), (0.042, 0.042, 0.085), segments=14, ring_count=10, mat_idx=1)
    add_part_Limb(bm, (0, 0, 0.09), (0, 0, 0.24), 0.016, 0.011, segments=10, mat_idx=2)
    add_part_Limb(bm, (0, 0, 0.24), (0, 0, 0.42), 0.013, 0.010, segments=10, mat_idx=3)
    add_part_sphere(bm, (0, 0, 0.43), (0.018, 0.018, 0.022), segments=10, ring_count=8, mat_idx=3)
    ensure_box_uvs(bm, "UVMap", scale=3.0)
    finalize_mesh("GalatamaBobber", bm, [m_brass, m_balsa_dk, m_white, m_neon])
    export_glb("bobber_galatama.glb")

    # 3B. Handheld Serokan Ikan
    reset_scene()
    m_alu = make_mat("Mat_Aluminum", (0.76, 0.79, 0.82), roughness=0.32, metallic=0.82)
    m_grip = make_mat("Mat_NetGrip", (0.14, 0.14, 0.16), roughness=0.80)
    m_net = make_mat("Mat_NetMesh", (0.16, 0.34, 0.28), roughness=0.85, alpha=0.68)
    bm = bmesh.new()
    add_part_Limb(bm, (0, 0.15, 0), (0, -0.95, 0), 0.016, 0.014, segments=10, mat_idx=0)
    add_part_Limb(bm, (0, 0.20, 0), (0, 0.0, 0), 0.020, 0.019, segments=10, mat_idx=1)
    # Hoop ring (12 segments) + basket cone
    hoop_c = Vector((0, -1.25, 0))
    rx, ry = 0.24, 0.30
    for i in range(14):
        a0 = (i / 14.0) * math.tau
        a1 = ((i + 1) / 14.0) * math.tau
        p0 = hoop_c + Vector((math.cos(a0) * rx, math.sin(a0) * ry, 0))
        p1 = hoop_c + Vector((math.cos(a1) * rx, math.sin(a1) * ry, 0))
        add_part_Limb(bm, p0, p1, 0.010, 0.010, segments=6, mat_idx=0)
    add_part_Limb(bm, (0, -1.25, 0.0), (0, -1.25, -0.34), 0.25, 0.10, segments=14, mat_idx=2)
    ensure_box_uvs(bm, "UVMap", scale=2.0)
    finalize_mesh("LandingNetHand", bm, [m_alu, m_grip, m_net])
    export_glb("landing_net_hand.glb")


# ==============================================================================
# 4. AUTHENTIC INDONESIAN GALATAMA LAPAK STATION & UMBRELLA
# ==============================================================================
def build_lapak_and_umbrella():
    reset_scene()
    m_conc = make_mat("Mat_WeatheredConcrete", (0.48, 0.46, 0.43), roughness=0.92)
    m_moss = make_mat("Mat_DampConcreteEdge", (0.24, 0.29, 0.21), roughness=0.94)
    m_pipe = make_mat("Mat_PaintedIron", (0.14, 0.17, 0.21), roughness=0.52, metallic=0.62)
    m_towel = make_mat("Mat_LapakTowel", (0.76, 0.78, 0.80), roughness=0.88)
    # Authentic Molded Royal-Blue Indonesian Galatama Plastic Chair & Deep-Blue Empang Bucket!
    m_chair = make_mat("Mat_PlasticChair", (0.018, 0.16, 0.62), roughness=0.34)
    m_bucket = make_mat("Mat_PaintBucket", (0.015, 0.09, 0.46), roughness=0.40)
    m_bowl = make_mat("Mat_BaitBowlRed", (0.76, 0.36, 0.14), roughness=0.48)
    m_bag = make_mat("Mat_TackleBag", (0.09, 0.10, 0.12), roughness=0.76)
    m_steel = make_mat("Mat_Stainless", (0.82, 0.85, 0.88), roughness=0.22, metallic=0.92)
    m_accent = make_mat("Mat_LapakAccent", (0.76, 0.56, 0.26), roughness=0.62)  # Bait dough / bag trim

    mats = [m_conc, m_moss, m_pipe, m_towel, m_chair, m_bucket, m_bowl, m_bag, m_steel, m_accent]
    bm = bmesh.new()

    # 1. Weathered Concrete Lapak Platform + Chamfered Damp Mossy Pond Curb + Subtle Expansion Seam
    add_part_box(bm, (0.0, 0.06, 0.042), (1.88, 1.74, 0.096), mat_idx=0)
    add_part_box(bm, (0.0, -0.78, 0.052), (1.90, 0.17, 0.116), mat_idx=1)
    add_part_box(bm, (0.0, -0.69, 0.094), (1.88, 0.016, 0.008), mat_idx=2)

    # 2. Ergonomic Contoured Molded Indonesian Blue Plastic Galatama Chair (Napolly / Olympic Empang style!)
    # Sculpted curved seat pan with rolled waterfall front lip & subtle hip contour
    seat_prev = None
    seat_xs = [-0.23, -0.17, -0.09, 0.0, 0.09, 0.17, 0.23]
    for yi, (sy, sz_off) in enumerate([(-0.155, -0.014), (-0.125, 0.004), (-0.02, 0.000), (0.10, -0.006), (0.21, 0.004), (0.255, 0.014)]):
        row = []
        for sx in seat_xs:
            scoop = 0.012 * ((sx / 0.23) ** 2)
            v_top = bm.verts.new((sx, sy, 0.448 + sz_off + scoop))
            v_bot = bm.verts.new((sx, sy, 0.418 + sz_off + scoop * 0.6))
            row.append((v_top, v_bot))
        if seat_prev:
            for xi in range(len(seat_xs) - 1):
                for q in (
                    (seat_prev[xi][0], seat_prev[xi + 1][0], row[xi + 1][0], row[xi][0]),
                    (row[xi][1], row[xi + 1][1], seat_prev[xi + 1][1], seat_prev[xi][1]),
                ):
                    f = bm.faces.new(q)
                    f.smooth = True
                    f.material_index = 4
            # Side skirt edges
            for edge_i, flip in ((0, False), (len(seat_xs) - 1, True)):
                q = (seat_prev[edge_i][0], row[edge_i][0], row[edge_i][1], seat_prev[edge_i][1])
                if flip:
                    q = q[::-1]
                f = bm.faces.new(q)
                f.smooth = True
                f.material_index = 4
        seat_prev = row
    # Front waterfall lip & rear skirt edge
    for xi in range(len(seat_xs) - 1):
        f1 = bm.faces.new((seat_prev[xi][0], seat_prev[xi + 1][0], seat_prev[xi + 1][1], seat_prev[xi][1]))
        f1.smooth = True
        f1.material_index = 4

    # Contoured Curved Wrap-Around Backrest Frame + 7 Breathable Rib Slats + Curved Armrests!
    for i in range(-3, 4):
        x = i * 0.062
        y_arch = 0.285 - 1.05 * (x * x)
        top_z = 0.895 - 0.85 * (x * x)
        add_part_Limb(bm, (x, y_arch - 0.055, 0.44), (x, y_arch, top_z), 0.020, 0.017, segments=10, mat_idx=4)
    # Smooth curved backrest outer hoop & lumbar cross-rib
    for z_rail, r_rail in ((0.895, 0.028), (0.660, 0.016)):
        for i in range(-10, 10):
            x0, x1 = i * 0.0235, (i + 1) * 0.0235
            y0, y1 = 0.285 - 1.05 * (x0 * x0), 0.285 - 1.05 * (x1 * x1)
            z0 = z_rail - (0.85 * (x0 * x0) if z_rail > 0.8 else 0.15 * (x0 * x0))
            z1 = z_rail - (0.85 * (x1 * x1) if z_rail > 0.8 else 0.15 * (x1 * x1))
            add_part_Limb(bm, (x0, y0, z0), (x1, y1, z1), r_rail, r_rail, segments=10, mat_idx=4)
    # Ergonomic swept armrests flowing smoothly from backrest sides down into front legs
    for ax in (-0.238, 0.238):
        add_part_Limb(bm, (ax * 0.96, 0.24, 0.62), (ax, 0.04, 0.60), 0.022, 0.023, segments=10, mat_idx=4)
        add_part_Limb(bm, (ax, 0.04, 0.60), (ax, -0.115, 0.585), 0.023, 0.020, segments=10, mat_idx=4)
        add_part_Limb(bm, (ax, -0.115, 0.585), (ax * 0.95, -0.125, 0.43), 0.019, 0.021, segments=10, mat_idx=4)
    # Splayed molded legs + rubber feet + stabilizing cross-braces
    for lx in (-0.22, 0.22):
        for ly in (-0.14, 0.26):
            add_part_Limb(bm, (lx * 1.08, ly * 1.08, 0.09), (lx * 0.92, ly * 0.92, 0.43), 0.020, 0.027, segments=10, mat_idx=4)
            add_part_Limb(bm, (lx * 1.09, ly * 1.09, 0.082), (lx * 1.08, ly * 1.08, 0.105), 0.022, 0.021, segments=8, mat_idx=2)
    add_part_Limb(bm, (-0.22, -0.14, 0.22), (0.22, -0.14, 0.22), 0.013, 0.013, segments=8, mat_idx=4)
    add_part_Limb(bm, (-0.22, 0.25, 0.22), (0.22, 0.25, 0.22), 0.013, 0.013, segments=8, mat_idx=4)

    # 3. Softly Draped Curved Hand-Towel over Right Backrest Corner (smooth cloth waves, ZERO boxy slabs!)
    towel_prev = None
    towel_curve = [
        (0.21, 0.72), (0.22, 0.80), (0.245, 0.88), (0.285, 0.922),
        (0.325, 0.88), (0.340, 0.79), (0.345, 0.69), (0.348, 0.60),
    ]
    for ty, tz in towel_curve:
        row = []
        for ti in range(7):
            u = ti / 6.0
            tx = 0.03 + u * 0.19
            wave = 0.008 * math.sin(u * math.tau * 1.5 + tz * 9.0)
            row.append((bm.verts.new((tx, ty + wave, tz)), bm.verts.new((tx, ty + wave - 0.014, tz - 0.004))))
        if towel_prev:
            for ti in range(6):
                for q in (
                    (towel_prev[ti][0], towel_prev[ti + 1][0], row[ti + 1][0], row[ti][0]),
                    (row[ti][1], row[ti + 1][1], towel_prev[ti + 1][1], towel_prev[ti][1]),
                ):
                    f = bm.faces.new(q)
                    f.smooth = True
                    f.material_index = 3
        towel_prev = row

    # 4. Stainless V-Notch Rod Holder (Jagak Joran) with Soft Rubber Cushion Rest at Water Curb
    add_part_Limb(bm, (0.18, -0.68, 0.08), (0.18, -0.68, 0.56), 0.014, 0.012, segments=10, mat_idx=8)
    add_part_Limb(bm, (0.18, -0.68, 0.55), (0.125, -0.70, 0.645), 0.010, 0.008, segments=8, mat_idx=8)
    add_part_Limb(bm, (0.18, -0.68, 0.55), (0.235, -0.70, 0.645), 0.010, 0.008, segments=8, mat_idx=8)
    add_part_sphere(bm, (0.18, -0.685, 0.56), (0.020, 0.018, 0.016), segments=10, ring_count=6, mat_idx=2)

    # 5. Authentic Open-Top Empang Bucket (Hollow Rim + Water Inside + Curved Wire Handle!)
    bx, by = -0.56, -0.25
    add_part_Limb(bm, (bx, by, 0.09), (bx, by, 0.415), 0.138, 0.164, segments=20, mat_idx=5)
    add_part_torus(bm, (bx, by, 0.422), major_r=0.168, minor_r=0.012, axis=(0.0, 0.0, 1.0), major_segs=22, minor_segs=8, mat_idx=5)
    # Recessed water disc near top & stainless wire bail draped down front edge
    add_part_Limb(bm, (bx, by, 0.365), (bx, by, 0.372), 0.152, 0.152, segments=18, mat_idx=1)
    bail_a = [
        (bx - 0.172, by, 0.41), (bx - 0.14, by - 0.14, 0.30),
        (bx, by - 0.195, 0.25), (bx + 0.14, by - 0.14, 0.30), (bx + 0.172, by, 0.41),
    ]
    for bi in range(len(bail_a) - 1):
        add_part_Limb(bm, bail_a[bi], bail_a[bi + 1], 0.004, 0.004, segments=6, mat_idx=8)

    # 6. Open Oplosan Bait Bowl with Sculpted Pelet Dough Mound Inside
    ox, oy = -0.52, -0.56
    add_part_Limb(bm, (ox, oy, 0.09), (ox, oy, 0.195), 0.098, 0.136, segments=18, mat_idx=6)
    add_part_torus(bm, (ox, oy, 0.200), major_r=0.138, minor_r=0.009, axis=(0.0, 0.0, 1.0), major_segs=18, minor_segs=6, mat_idx=6)
    add_part_sphere(bm, (ox, oy, 0.180), (0.092, 0.088, 0.042), segments=14, ring_count=8, mat_idx=9)

    # 7. Contoured Tactical Tackle Duffel Bag (Tas Pancing) + Resting Landing Net
    add_part_sphere(bm, (0.56, -0.08, 0.22), (0.165, 0.225, 0.135), segments=16, ring_count=10, mat_idx=7)
    add_part_box(bm, (0.56, -0.08, 0.14), (0.28, 0.38, 0.10), rot_euler=(0, 0, 0.10), mat_idx=7)
    add_part_box(bm, (0.42, -0.08, 0.21), (0.05, 0.26, 0.14), rot_euler=(0, 0, 0.10), mat_idx=2)
    add_part_Limb(bm, (0.56, -0.26, 0.33), (0.56, 0.10, 0.33), 0.012, 0.012, segments=8, mat_idx=9)
    # Resting Serokan aluminum handle & hollow hoop beside platform edge
    add_part_Limb(bm, (0.72, 0.35, 0.115), (0.74, -0.72, 0.125), 0.013, 0.013, segments=8, mat_idx=8)
    add_part_torus(bm, (0.74, -0.92, 0.125), major_r=0.185, minor_r=0.010, axis=(0.0, 0.0, 1.0), major_segs=18, minor_segs=6, mat_idx=8)

    ensure_box_uvs(bm, "UVMap", scale=1.0)
    station = finalize_mesh("GalatamaLapak", bm, mats)
    save_blend("tackle/lapak_station.blend")
    export_glb("lapak_station.glb")

    # 4B. Striped Galatama Umbrella (Payung Kolam) for alternating/corner shaded stalls
    reset_scene()
    m_pole = make_mat("Mat_UmbrellaPole", (0.78, 0.80, 0.82), roughness=0.35, metallic=0.80)
    m_umb1 = make_mat("Mat_UmbBlue", (0.12, 0.42, 0.74), roughness=0.62)
    m_umb2 = make_mat("Mat_UmbYellow", (0.94, 0.76, 0.14), roughness=0.62)
    bm = bmesh.new()
    add_part_Limb(bm, (0, 0, 0.0), (0, 0, 2.38), 0.020, 0.018, segments=10, mat_idx=0)
    # 8-panel alternating colored octagonal umbrella canopy
    segs = 8
    r_can = 1.25
    for i in range(segs):
        a0 = (i / segs) * math.tau
        a1 = ((i + 1) / segs) * math.tau
        mid_a = (a0 + a1) * 0.5
        p_mid = Vector((math.cos(mid_a) * r_can * 0.55, math.sin(mid_a) * r_can * 0.55, 2.24))
        add_part_box(bm, p_mid, (0.92, 0.68, 0.025), rot_euler=(0.24 * math.sin(mid_a), -0.24 * math.cos(mid_a), mid_a), mat_idx=1 if i % 2 == 0 else 2)
    finalize_mesh("LapakUmbrella", bm, [m_pole, m_umb1, m_umb2])
    export_glb("umbrella_lapak.glb")


# ==============================================================================
# 5. INDONESIAN ENVIRONMENTAL STORYTELLING PROPS
# ==============================================================================
def build_indonesian_venue_props():
    # 5A. Warung Kopi Sederhana
    reset_scene()
    m_wood = make_mat("Mat_TeakWood", (0.42, 0.27, 0.15), roughness=0.82)
    m_bamboo = make_mat("Mat_Bamboo", (0.68, 0.58, 0.30), roughness=0.76)
    m_zinc = make_mat("Mat_WeatheredZinc", (0.48, 0.50, 0.52), roughness=0.62, metallic=0.45)
    m_red = make_mat("Mat_SachetRed", (0.86, 0.18, 0.14), roughness=0.50)
    m_yel = make_mat("Mat_SachetYellow", (0.95, 0.78, 0.12), roughness=0.50)
    m_grn = make_mat("Mat_SachetGreen", (0.18, 0.62, 0.26), roughness=0.50)
    m_bulb = make_mat("Mat_WarmLamp", (1.0, 0.88, 0.55), roughness=0.20, emission=(1.0, 0.82, 0.42, 2.4))
    mats = [m_wood, m_bamboo, m_zinc, m_red, m_yel, m_grn, m_bulb]

    bm = bmesh.new()
    # Floor slab & 4 timber corner posts
    add_part_box(bm, (0, 0, 0.06), (4.4, 2.8, 0.12), mat_idx=0)
    for px in (-2.0, 2.0):
        for py in (-1.2, 1.2):
            add_part_box(bm, (px, py, 1.45), (0.12, 0.12, 2.75), mat_idx=0)
    # Back bamboo wall & Front wooden serving counter
    add_part_box(bm, (0, 1.18, 1.35), (4.0, 0.08, 2.45), mat_idx=1)
    add_part_box(bm, (0, -1.05, 0.55), (3.9, 0.55, 0.95), mat_idx=0)
    add_part_box(bm, (0, -1.05, 1.05), (4.05, 0.65, 0.06), mat_idx=1)
    # Sloped corrugated zinc roof + front awning
    add_part_box(bm, (0, 0.0, 2.88), (4.9, 3.5, 0.07), rot_euler=(0.14, 0, 0), mat_idx=2)
    # Long wooden customer bench in front
    add_part_box(bm, (0, -1.75, 0.44), (3.2, 0.36, 0.05), mat_idx=0)
    for bx in (-1.3, 0.0, 1.3):
        add_part_box(bm, (bx, -1.75, 0.22), (0.08, 0.32, 0.42), mat_idx=0)
    # Iconic Indonesian hanging coffee sachet strings (Rencengan Kopi!), Thermos & Toples Kerupuk
    for i, sx in enumerate((-1.4, -0.95, -0.5, 0.9, 1.35)):
        mat_s = 3 + (i % 3)
        for k in range(5):
            add_part_box(bm, (sx, -1.02, 2.25 - k * 0.17), (0.14, 0.02, 0.14), mat_idx=mat_s)
    # Thermos & Glass Kerupuk Jars on counter
    add_part_Limb(bm, (0.35, -1.02, 1.08), (0.35, -1.02, 1.48), 0.10, 0.09, segments=12, mat_idx=3)
    add_part_Limb(bm, (-0.10, -1.02, 1.08), (-0.10, -1.02, 1.38), 0.12, 0.12, segments=12, mat_idx=4)
    # Warm glowing warung bulb
    add_part_sphere(bm, (0, -0.4, 2.55), (0.09, 0.09, 0.11), segments=10, ring_count=8, mat_idx=6)

    finalize_mesh("WarungKopi", bm, mats)
    export_glb("warung_kopi.glb")

    # 5B. Saung Bambu Sunda (Pondside Gazebo)
    reset_scene()
    m_bmb = make_mat("Mat_SaungBamboo", (0.64, 0.54, 0.28), roughness=0.78)
    m_dkw = make_mat("Mat_SaungDeck", (0.38, 0.25, 0.14), roughness=0.84)
    m_ijuk = make_mat("Mat_SaungThatch", (0.34, 0.24, 0.16), roughness=0.94)
    bm = bmesh.new()
    # Raised bamboo sitting platform (lesehan)
    add_part_box(bm, (0, 0, 0.48), (3.2, 3.2, 0.10), mat_idx=1)
    for px in (-1.45, 1.45):
        for py in (-1.45, 1.45):
            add_part_Limb(bm, (px, py, 0.0), (px, py, 2.45), 0.085, 0.075, segments=10, mat_idx=0)
    # Bamboo perimeter backrest rails
    add_part_box(bm, (0, 1.45, 0.85), (2.9, 0.07, 0.32), mat_idx=0)
    add_part_box(bm, (-1.45, 0, 0.85), (0.07, 2.9, 0.32), mat_idx=0)
    add_part_box(bm, (1.45, 0, 0.85), (0.07, 2.9, 0.32), mat_idx=0)
    # Pyramid tropical pitched roof
    add_part_Limb(bm, (0, 0, 2.38), (0, 0, 3.55), 2.55, 0.08, segments=4, smooth=False, mat_idx=2)
    finalize_mesh("SaungBambu", bm, [m_bmb, m_dkw, m_ijuk])
    export_glb("saung_bambu.glb")

    # 5C. Tropical Coconut Palm (Pohon Kelapa)
    reset_scene()
    m_trunk = make_mat("Mat_PalmTrunk", (0.44, 0.36, 0.28), roughness=0.90)
    m_leaf = make_mat("Mat_PalmFrond", (0.18, 0.46, 0.18), roughness=0.68)
    m_coco = make_mat("Mat_Coconut", (0.36, 0.42, 0.14), roughness=0.72)
    bm = bmesh.new()
    pts = [
        (0.0, 0.0, 0.0),
        (0.18, -0.10, 1.4),
        (0.42, -0.22, 2.9),
        (0.60, -0.32, 4.4),
        (0.68, -0.38, 5.8),
    ]
    rads = [0.24, 0.20, 0.17, 0.14, 0.12]
    for i in range(len(pts) - 1):
        add_part_Limb(bm, pts[i], pts[i + 1], rads[i], rads[i + 1], segments=10, mat_idx=0)
    top = Vector(pts[-1])
    for c_ang in (0.0, 1.6, 3.2, 4.8):
        add_part_sphere(bm, top + Vector((math.cos(c_ang) * 0.16, math.sin(c_ang) * 0.16, -0.12)), (0.11, 0.11, 0.13), segments=8, ring_count=6, mat_idx=2)
    # 9 Arched multi-segment palm fronds
    for i in range(9):
        az = (i / 9.0) * math.tau
        dx, dy = math.cos(az), math.sin(az)
        droop = 0.15 if i % 2 == 0 else -0.05
        p1 = top + Vector((dx * 1.1, dy * 1.1, 0.45 + droop))
        p2 = top + Vector((dx * 2.2, dy * 2.2, -0.25 + droop))
        mid1 = (top + p1) * 0.5
        mid2 = (p1 + p2) * 0.5
        add_part_box(bm, mid1, (0.42, 1.25, 0.03), rot_euler=(-0.32, 0.0, az + math.pi * 0.5), mat_idx=1)
        add_part_box(bm, mid2, (0.34, 1.25, 0.025), rot_euler=(0.48, 0.0, az + math.pi * 0.5), mat_idx=1)
    finalize_mesh("CoconutPalm", bm, [m_trunk, m_leaf, m_coco])
    export_glb("tropical_coconut_palm.glb")

    # 5D. Tropical Banana Plant Cluster (Pohon Pisang)
    reset_scene()
    m_bstem = make_mat("Mat_BananaStem", (0.36, 0.52, 0.22), roughness=0.75)
    m_bleaf = make_mat("Mat_BananaLeaf", (0.24, 0.58, 0.20), roughness=0.58)
    bm = bmesh.new()
    for ox, oy, sc in ((0.0, 0.0, 1.0), (0.55, 0.35, 0.72)):
        base = Vector((ox, oy, 0.0))
        crown = Vector((ox, oy, 2.1 * sc))
        add_part_Limb(bm, base, crown, 0.15 * sc, 0.10 * sc, segments=10, mat_idx=0)
        for i in range(6):
            az = (i / 6.0) * math.tau + ox
            dx, dy = math.cos(az), math.sin(az)
            leaf_c = crown + Vector((dx * 0.85 * sc, dy * 0.85 * sc, 0.18 * sc))
            add_part_box(bm, leaf_c, (0.52 * sc, 1.65 * sc, 0.02), rot_euler=(0.25, 0.0, az + math.pi * 0.5), mat_idx=1)
    finalize_mesh("BananaCluster", bm, [m_bstem, m_bleaf])
    export_glb("tropical_banana_cluster.glb")

    # 5E. Iconic Orange Indonesian Toren Air (Water Tank Tower)
    reset_scene()
    m_st = make_mat("Mat_TowerSteel", (0.24, 0.27, 0.30), roughness=0.60, metallic=0.65)
    m_or = make_mat("Mat_TorenOrange", (0.94, 0.42, 0.08), roughness=0.42)
    bm = bmesh.new()
    for px in (-0.65, 0.65):
        for py in (-0.65, 0.65):
            add_part_Limb(bm, (px, py, 0.0), (px * 0.85, py * 0.85, 3.2), 0.045, 0.04, segments=8, mat_idx=0)
    add_part_box(bm, (0, 0, 3.22), (1.35, 1.35, 0.08), mat_idx=0)
    add_part_Limb(bm, (0, 0, 3.26), (0, 0, 4.75), 0.62, 0.62, segments=18, mat_idx=1)
    add_part_sphere(bm, (0, 0, 4.75), (0.62, 0.62, 0.22), segments=18, ring_count=8, mat_idx=1)
    add_part_Limb(bm, (0, 0, 4.92), (0, 0, 5.06), 0.20, 0.20, segments=12, mat_idx=0)
    finalize_mesh("TorenAirTower", bm, [m_st, m_or])
    export_glb("toren_air.glb")

    # 5F. Floating Pond Paddlewheel Aerator (Kincir Air Empang) with independently spinning L/R PaddleWheels!
    reset_scene()
    m_flt = make_mat("Mat_FloatBlue", (0.10, 0.38, 0.72), roughness=0.48)
    m_whl = make_mat("Mat_PaddleYellow", (0.94, 0.78, 0.12), roughness=0.50)
    m_mtr = make_mat("Mat_MotorCover", (0.88, 0.90, 0.92), roughness=0.45)
    bm = bmesh.new()
    for fx in (-0.68, 0.68):
        add_part_Limb(bm, (fx, -0.85, 0.06), (fx, 0.85, 0.06), 0.12, 0.12, segments=10, mat_idx=0)
    add_part_box(bm, (0, 0, 0.16), (1.45, 0.14, 0.06), mat_idx=0)
    add_part_sphere(bm, (0, 0, 0.30), (0.24, 0.32, 0.22), segments=12, ring_count=8, mat_idx=2)
    finalize_mesh("AeratorFrame", bm, [m_flt, m_whl, m_mtr])

    # Twin 6-blade PaddleWheel objects pivoted at axle height (z=0.18) so Godot spins them smoothly!
    for wname, wx in (("PaddleWheelL", -0.42), ("PaddleWheelR", 0.42)):
        bm_w = bmesh.new()
        add_part_Limb(bm_w, (-0.15, 0, 0), (0.15, 0, 0), 0.14, 0.14, segments=12, mat_idx=1)
        for bi in range(6):
            ang = (bi / 6.0) * math.tau
            by = math.cos(ang) * 0.24
            bz = math.sin(ang) * 0.24
            add_part_box(bm_w, (0.0, by, bz), (0.28, 0.16, 0.028), rot_euler=(ang, 0.0, 0.0), mat_idx=1)
        wobj = finalize_mesh(wname, bm_w, [m_flt, m_whl, m_mtr])
        wobj.location = (wx, 0.0, 0.18)
    export_glb("aerator_kincir.glb")

    # 5G. Trackside Galatama Tournament Spanduk Banner
    reset_scene()
    m_bpost = make_mat("Mat_BannerBamboo", (0.62, 0.52, 0.26), roughness=0.80)
    m_cloth = make_mat("Mat_BannerRedGold", (0.78, 0.16, 0.14), roughness=0.65)
    m_trim = make_mat("Mat_BannerGoldTrim", (0.95, 0.78, 0.16), roughness=0.55)
    bm = bmesh.new()
    for bx in (-2.1, 2.1):
        add_part_Limb(bm, (bx, 0, 0.0), (bx, 0, 2.25), 0.05, 0.045, segments=8, mat_idx=0)
    add_part_box(bm, (0, -0.02, 1.55), (4.1, 0.03, 0.95), mat_idx=1)
    add_part_box(bm, (0, -0.03, 2.02), (4.14, 0.04, 0.08), mat_idx=2)
    add_part_box(bm, (0, -0.03, 1.08), (4.14, 0.04, 0.08), mat_idx=2)
    finalize_mesh("GalatamaBanner", bm, [m_bpost, m_cloth, m_trim])
    export_glb("galatama_banner.glb")


# ==============================================================================
# 6. DETAILED 6-BONE RIGGED GALATAMA LELE & CARP MODELS (ZERO PRIMITIVE FISH!)
# ==============================================================================
def _apply_fish_side_uvs(bm, y_min, y_max, z_min, z_max):
    """Orthographic side-profile UV projection (snout=U0, tail=U1, ventral=V0, dorsal=V1)."""
    uv_layer = bm.loops.layers.uv.get("UVMap")
    if uv_layer is None:
        uv_layer = bm.loops.layers.uv.new("UVMap")
    dy = max(0.001, y_max - y_min)
    dz = max(0.001, z_max - z_min)
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            u = max(0.004, min(0.996, (co.y - y_min) / dy))
            v = max(0.004, min(0.996, (co.z - z_min) / dz))
            lp[uv_layer].uv = (u, v)


def _add_welded_caudal_fin(bm, root_y, root_z_top, root_z_bot, root_half_w, outline_pts, mat_idx, rec_fn):
    """True 3D seamlessly welded caudal fin web embedded inside the caudal peduncle (ZERO gap/pinch!)."""
    n = len(outline_pts)
    mid_ring_l, mid_ring_r = [], []
    root_ring_l, root_ring_r = [], []
    tip_ring = []
    for i, (ty, tz) in enumerate(outline_pts):
        frac = 1.0 - (i / float(max(1, n - 1)))  # 1 at top -> 0 at bottom
        rz = root_z_bot + (root_z_top - root_z_bot) * frac
        ry = root_y - 0.024
        my = ry + (ty - ry) * 0.44
        mz = rz + (tz - rz) * 0.48
        w_root = root_half_w * (0.65 + 0.35 * math.sin(frac * math.pi))
        w_mid = max(0.0022, root_half_w * 0.36)
        rl = bm.verts.new((-w_root, ry, rz))
        rr = bm.verts.new((w_root, ry, rz))
        ml = bm.verts.new((-w_mid, my, mz))
        mr = bm.verts.new((w_mid, my, mz))
        tp = bm.verts.new((0.0, ty, tz))
        rec_fn([rl, rr], ry + 0.015)
        rec_fn([ml, mr], my)
        rec_fn([tp], ty)
        root_ring_l.append(rl)
        root_ring_r.append(rr)
        mid_ring_l.append(ml)
        mid_ring_r.append(mr)
        tip_ring.append(tp)
    for i in range(n - 1):
        # Smooth double-sided 3D fin web (Left -X and Right +X surfaces)
        for quad in (
            (root_ring_l[i], mid_ring_l[i], mid_ring_l[i + 1], root_ring_l[i + 1]),
            (mid_ring_l[i], tip_ring[i], tip_ring[i + 1], mid_ring_l[i + 1]),
            (root_ring_r[i + 1], mid_ring_r[i + 1], mid_ring_r[i], root_ring_r[i]),
            (mid_ring_r[i + 1], tip_ring[i + 1], tip_ring[i], mid_ring_r[i]),
        ):
            f = bm.faces.new(quad)
            f.smooth = True
            f.material_index = mat_idx


def _add_fish_extra_bones(eb, jaw_pos, pec_pos):
    """Adds anatomical FishJaw + FinPec.L / FinPec.R bones while preserving all spine bones."""
    b_jaw = eb.new("FishJaw")
    b_jaw.head = Vector(jaw_pos)
    b_jaw.tail = Vector((jaw_pos[0], jaw_pos[1] - 0.045, jaw_pos[2] - 0.010))
    b_jaw.align_roll(Vector((0.0, 0.0, 1.0)))
    b_jaw.parent = eb["FishHead"]

    for side, sgn in (("L", 1.0), ("R", -1.0)):
        bp = eb.new(f"FinPec.{side}")
        bp.head = Vector((sgn * pec_pos[0], pec_pos[1], pec_pos[2]))
        bp.tail = Vector((sgn * (pec_pos[0] + 0.095), pec_pos[1] + 0.075, pec_pos[2] - 0.025))
        bp.align_roll(Vector((0.0, 0.0, 1.0)))
        bp.parent = eb["FishBody1"]


def build_galatama_fish_models():
    # 6A. Ultra-Detailed Authentic Indonesian Galatama Lele (Clarias gariepinus / Lele Sangkuriang & Babon)
    reset_scene()

    m_back = make_mat("Mat_LeleBodyWet", (0.20, 0.21, 0.17), roughness=0.14, metallic=0.06)
    m_lip = make_mat("Mat_LeleMouth", (0.24, 0.18, 0.16), roughness=0.28)
    m_fin = make_mat("Mat_LeleFin", (0.18, 0.17, 0.14), roughness=0.20)
    m_barbel = make_mat("Mat_LeleBarbel", (0.14, 0.13, 0.11), roughness=0.22)
    mats = [m_back, m_lip, m_fin, m_barbel]

    arm_data = bpy.data.armatures.new("LeleArmature")
    arm_obj = bpy.data.objects.new("LeleRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    stops = [-0.02, 0.20, 0.40, 0.60, 0.78, 0.90, 1.04]
    bnames = ["FishHead", "FishBody1", "FishBody2", "FishTail1", "FishTail2", "FishCaudal"]
    for i, bn in enumerate(bnames):
        b = eb.new(bn)
        b.head = Vector((0.0, stops[i], 0.0))
        b.tail = Vector((0.0, stops[i + 1], 0.0))
        b.align_roll(Vector((0.0, 0.0, 1.0)))
        if i > 0:
            b.parent = eb[bnames[i - 1]]
            b.use_connect = True
    _add_fish_extra_bones(eb, (0.0, 0.04, -0.014), (0.104, 0.21, -0.024))
    all_lele_bones = bnames + ["FishJaw", "FinPec.L", "FinPec.R"]
    bpy.ops.object.mode_set(mode="OBJECT")

    def spine_weights_for_y(y_val, stop_arr, bone_arr):
        for bi in range(len(bone_arr)):
            mid_y = 0.5 * (stop_arr[bi] + stop_arr[bi + 1])
            if bi == 0 and y_val <= mid_y:
                return [(bone_arr[0], 1.0)]
            if bi == len(bone_arr) - 1 and y_val >= mid_y:
                return [(bone_arr[-1], 1.0)]
            next_mid = 0.5 * (stop_arr[min(bi + 1, len(bone_arr) - 1)] + stop_arr[min(bi + 2, len(bone_arr))])
            if mid_y <= y_val <= next_mid and bi < len(bone_arr) - 1:
                u = (y_val - mid_y) / max(0.001, next_mid - mid_y)
                return [(bone_arr[bi], 1.0 - u), (bone_arr[bi + 1], u)]
        return [(bone_arr[-1], 1.0)]

    bm = bmesh.new()
    vweights = {} # vert -> list[(bone_name, weight)]

    def rec_smooth(verts, y_override=None):
        bm.verts.ensure_lookup_table()
        for v in verts:
            yv = v.co.y if y_override is None else y_override
            vweights[v] = spine_weights_for_y(yv, stops, bnames)

    # 20-section x 28-radial smooth anatomical Clarias catfish loft:
    # Broad depressed head -> muscular rounded shoulder -> sleek laterally-compressed tail!
    profile = [
        (-0.028, 0.056, 0.011, 0.009, -0.002),
        (-0.010, 0.084, 0.020, 0.015, -0.001),
        (0.020,  0.106, 0.032, 0.022,  0.001),
        (0.060,  0.120, 0.043, 0.030,  0.003),
        (0.110,  0.128, 0.052, 0.038,  0.004),
        (0.165,  0.126, 0.060, 0.046,  0.005),
        (0.225,  0.118, 0.068, 0.055,  0.005),
        (0.295,  0.108, 0.074, 0.061,  0.004),
        (0.370,  0.098, 0.076, 0.062,  0.003),
        (0.450,  0.086, 0.074, 0.059,  0.002),
        (0.530,  0.073, 0.070, 0.055,  0.001),
        (0.610,  0.060, 0.065, 0.050,  0.000),
        (0.690,  0.047, 0.059, 0.045,  0.000),
        (0.765,  0.035, 0.053, 0.040,  0.000),
        (0.835,  0.024, 0.046, 0.035,  0.000),
        (0.895,  0.016, 0.039, 0.030,  0.000),
        (0.935,  0.011, 0.034, 0.026,  0.000),
    ]
    ring_segs = 28
    rings_verts = []
    for y_p, wx, h_top, h_bot, z_off in profile:
        ring = []
        for si in range(ring_segs):
            ang = (si / float(ring_segs)) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            hz = h_top if sa >= 0.0 else h_bot
            # Flatten skull roof slightly on head for authentic Clarias look
            if y_p < 0.17 and sa > 0.25:
                hz *= 0.90
            v = bm.verts.new((ca * wx, y_p, z_off + sa * hz))
            ring.append(v)
            rec_smooth([v], y_p)
        rings_verts.append(ring)

    for ri in range(len(rings_verts) - 1):
        r0 = rings_verts[ri]
        r1 = rings_verts[ri + 1]
        y_mid = (profile[ri][0] + profile[ri + 1][0]) * 0.5
        for si in range(ring_segs):
            sn = (si + 1) % ring_segs
            ang_mid = ((si + 0.5) / float(ring_segs)) * math.tau
            # Outward-facing quad winding: (r0[si], r1[si], r1[sn], r0[sn]) -> +Z dorsal / +X flank outward!
            f = bm.faces.new((r0[si], r1[si], r1[sn], r0[sn]))
            f.smooth = True
            f.material_index = 1 if (y_mid < 0.008 and abs(math.sin(ang_mid)) < 0.42) else 0

    # Recessed dark mouth cleft at snout tip (outward -Y)
    mouth_in = bm.verts.new((0.0, -0.012, -0.003))
    rec_smooth([mouth_in], -0.02)
    for si in range(ring_segs):
        sn = (si + 1) % ring_segs
        f = bm.faces.new((mouth_in, rings_verts[0][si], rings_verts[0][sn]))
        f.smooth = True
        f.material_index = 1

    tail_cap = bm.verts.new((0.0, 0.945, 0.0))
    rec_smooth([tail_cap], 0.945)
    last_r = rings_verts[-1]
    for si in range(ring_segs):
        sn = (si + 1) % ring_segs
        f = bm.faces.new((last_r[si], tail_cap, last_r[sn]))
        f.smooth = True
        f.material_index = 0

    # Continuous Sculpted Dorsal Ribbon Fin (Y = 0.24 .. 0.91) & Anal Ribbon Fin (Y = 0.48 .. 0.91)
    def add_ribbon_fin(y_start, y_end, steps, is_dorsal):
        prev_pair = None
        for st in range(steps + 1):
            u = st / float(steps)
            yp = y_start + (y_end - y_start) * u
            taper = math.sin(min(1.0, u * 1.12) * math.pi * 0.88)
            scallop = 1.0 - 0.07 * abs(math.sin(u * steps * math.pi))
            if is_dorsal:
                base_z = 0.068 - 0.034 * u
                tip_z = base_z + (0.044 + 0.012 * u) * max(0.22, taper) * scallop
            else:
                base_z = -(0.052 - 0.026 * u)
                tip_z = base_z - 0.038 * max(0.22, taper) * scallop
            v_l = bm.verts.new((-0.0028, yp, base_z))
            v_r = bm.verts.new((0.0028, yp, base_z))
            v_t = bm.verts.new((0.0, yp + 0.012, tip_z))
            rec_smooth([v_l, v_r, v_t], yp)
            if prev_pair is not None:
                pl, pr, pt = prev_pair
                for quad in ((pl, v_l, v_t, pt), (v_r, pr, pt, v_t)):
                    qf = bm.faces.new(quad)
                    qf.smooth = True
                    qf.material_index = 2
            prev_pair = (v_l, v_r, v_t)

    add_ribbon_fin(0.25, 0.91, 16, True)
    add_ribbon_fin(0.47, 0.91, 12, False)

    # Rounded Fan Paddle Caudal Tail (seamlessly welded 3D web embedded into peduncle!)
    lele_caudal_pts = []
    for fi in range(13):
        ang = 0.52 * math.pi - (fi / 12.0) * (1.04 * math.pi)
        rad_y = 0.125 - 0.020 * abs(math.sin(ang))
        rad_z = 0.086
        lele_caudal_pts.append((0.925 + math.cos(ang * 0.62) * rad_y, math.sin(ang) * rad_z))
    _add_welded_caudal_fin(bm, 0.930, 0.034, -0.026, 0.011, lele_caudal_pts, 2, rec_smooth)

    # 8 Sweeping Curved Catfish Barbels (eyes painted cleanly on UV albedo texture — zero double-eye spheres!)
    for sx in (-1.0, 1.0):

        barbel_curves = [
            [(sx * 0.088, -0.006, -0.003), (sx * 0.145, 0.048, -0.016), (sx * 0.188, 0.145, -0.036), (sx * 0.205, 0.255, -0.056), 0.0056],
            [(sx * 0.048, 0.016, 0.020), (sx * 0.076, 0.054, 0.028), (sx * 0.098, 0.112, 0.022), (sx * 0.112, 0.168, 0.012), 0.0036],
            [(sx * 0.062, 0.002, -0.016), (sx * 0.100, 0.062, -0.042), (sx * 0.125, 0.138, -0.060), (sx * 0.136, 0.202, -0.072), 0.0042],
            [(sx * 0.032, 0.006, -0.018), (sx * 0.050, 0.056, -0.044), (sx * 0.064, 0.114, -0.062), (sx * 0.070, 0.156, -0.070), 0.0032],
        ]
        for pts_b in barbel_curves:
            r_start = pts_b[4]
            coords = pts_b[:4]
            for seg_i in range(3):
                r0 = r_start * (1.0 - seg_i * 0.26)
                r1 = r_start * (1.0 - (seg_i + 1) * 0.28)
                rec_smooth(add_part_Limb(bm, coords[seg_i], coords[seg_i + 1], r0, max(0.0008, r1), segments=8, mat_idx=3), 0.06)

        # Fanned Pectoral Fin rigged to FinPec.L / FinPec.R!
        pec_bn = "FinPec.L" if sx > 0 else "FinPec.R"
        for pv in add_part_Limb(bm, (sx * 0.104, 0.21, -0.024), (sx * 0.222, 0.295, -0.054), 0.0085, 0.0025, segments=8, mat_idx=2):
            vweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        for pv in add_part_sphere(bm, (sx * 0.162, 0.275, -0.042), (0.064, 0.046, 0.005), segments=12, ring_count=8, mat_idx=2):
            vweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        rec_smooth(add_part_sphere(bm, (sx * 0.046, 0.46, -0.056), (0.030, 0.042, 0.004), segments=10, ring_count=6, mat_idx=2), 0.46)

    # Bind lower snout vertices partly to FishJaw for lifelike weigh-in breathing!
    for v in bm.verts:
        if v.co.y < 0.065 and v.co.z < -0.006:
            jw = max(0.0, min(0.85, (0.065 - v.co.y) / 0.075))
            vweights[v] = [("FishJaw", jw), ("FishHead", 1.0 - jw)]

    _apply_fish_side_uvs(bm, y_min=-0.028, y_max=1.050, z_min=-0.095, z_max=0.118)
    bm.verts.ensure_lookup_table()
    bone_vmap = {bn: [] for bn in all_lele_bones}
    for v, pairs in vweights.items():
        for bn, wval in pairs:
            if wval > 0.001 and bn in bone_vmap:
                bone_vmap[bn].append((v.index, wval))

    lele_mesh = finalize_mesh("LeleGalatamaMesh", bm, mats)
    for bn in all_lele_bones:
        vg = lele_mesh.vertex_groups.new(name=bn)
        for vidx, wval in bone_vmap[bn]:
            vg.add([vidx], wval, "REPLACE")
    lele_mesh.parent = arm_obj
    mod = lele_mesh.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    _author_fish_animations(arm_obj, bnames, "lele")
    save_blend("fish/lele_galatama.blend")
    export_glb("lele_galatama.glb", animations=True)

    # 6B. Smooth-Lofted Golden-Amber Indonesian Galatama Carp / Ikan Mas Indukan Babon (ikan_mas_galatama.glb)
    reset_scene()
    mc_body = make_mat("Mat_CarpScaleGold", (0.84, 0.56, 0.18), roughness=0.16, metallic=0.16)
    mc_fin = make_mat("Mat_CarpFinOrange", (0.82, 0.30, 0.12), roughness=0.20)
    cmats = [mc_body, mc_fin]

    c_arm_data = bpy.data.armatures.new("CarpArmature")
    c_arm = bpy.data.objects.new("LeleRig", c_arm_data)
    bpy.context.collection.objects.link(c_arm)
    bpy.context.view_layer.objects.active = c_arm
    bpy.ops.object.mode_set(mode="EDIT")
    ceb = c_arm_data.edit_bones
    cstops = [-0.02, 0.18, 0.40, 0.60, 0.78, 0.96]
    cbnames = ["FishHead", "FishBody1", "FishBody2", "FishTail1", "FishCaudal"]
    for i, bn in enumerate(cbnames):
        b = ceb.new(bn)
        b.head = Vector((0.0, cstops[i], 0.0))
        b.tail = Vector((0.0, cstops[i + 1], 0.0))
        b.align_roll(Vector((0.0, 0.0, 1.0)))
        if i > 0:
            b.parent = ceb[cbnames[i - 1]]
            b.use_connect = True
    _add_fish_extra_bones(ceb, (0.0, 0.03, -0.020), (0.088, 0.23, -0.060))
    all_carp_bones = cbnames + ["FishJaw", "FinPec.L", "FinPec.R"]
    bpy.ops.object.mode_set(mode="OBJECT")

    cbm = bmesh.new()
    cvweights = {}

    def crec_smooth(verts, y_override=None):
        cbm.verts.ensure_lookup_table()
        for v in verts:
            yv = v.co.y if y_override is None else y_override
            cvweights[v] = spine_weights_for_y(yv, cstops, cbnames)

    # Authentic deep-bodied Cyprinus carpio Babon loft with arched dorsal nuchal hump!
    c_profile = [
        (-0.022, 0.026, 0.018, 0.016, -0.008),
        (0.015,  0.048, 0.042, 0.034, -0.004),
        (0.070,  0.068, 0.074, 0.056,  0.002),
        (0.140,  0.082, 0.108, 0.078,  0.008),
        (0.220,  0.092, 0.142, 0.096,  0.014),
        (0.310,  0.096, 0.158, 0.106,  0.016),
        (0.410,  0.088, 0.152, 0.102,  0.012),
        (0.510,  0.074, 0.134, 0.090,  0.008),
        (0.610,  0.056, 0.106, 0.074,  0.004),
        (0.705,  0.038, 0.074, 0.054,  0.002),
        (0.785,  0.024, 0.054, 0.044,  0.000),
        (0.840,  0.015, 0.046, 0.038,  0.000),
    ]
    c_rings = []
    for y_p, wx, h_top, h_bot, z_off in c_profile:
        ring = []
        for si in range(26):
            ang = (si / 26.0) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            hz = h_top if sa >= 0.0 else h_bot
            v = cbm.verts.new((ca * wx, y_p, z_off + sa * hz))
            ring.append(v)
            crec_smooth([v], y_p)
        c_rings.append(ring)

    for ri in range(len(c_rings) - 1):
        r0, r1 = c_rings[ri], c_rings[ri + 1]
        for si in range(26):
            sn = (si + 1) % 26
            f = cbm.faces.new((r0[si], r1[si], r1[sn], r0[sn]))
            f.smooth = True
            f.material_index = 0

    c_nose = cbm.verts.new((0.0, -0.028, -0.010))
    crec_smooth([c_nose], -0.02)
    for si in range(26):
        sn = (si + 1) % 26
        f = cbm.faces.new((c_nose, c_rings[0][si], c_rings[0][sn]))
        f.smooth = True
        f.material_index = 0

    c_tail = cbm.verts.new((0.0, 0.855, 0.0))
    crec_smooth([c_tail], 0.85)
    for si in range(26):
        sn = (si + 1) % 26
        f = cbm.faces.new((c_rings[-1][si], c_tail, c_rings[-1][sn]))
        f.smooth = True
        f.material_index = 0

    # Tall Sweeping Carp Dorsal Fin + Deeply Forked Caudal Tail + Pectoral/Pelvic/Anal Fins + 2 Short Carp Barbels
    prev_d = None
    for di in range(11):
        u = di / 10.0
        yp = 0.25 + 0.44 * u
        base_z = 0.155 - 0.075 * u
        height_z = 0.088 * (1.0 - 0.45 * u) * math.sin(min(1.0, u * 4.0 + 0.25) * math.pi * 0.5)
        vl = cbm.verts.new((-0.003, yp, base_z))
        vr = cbm.verts.new((0.003, yp, base_z))
        vt = cbm.verts.new((0.0, yp + 0.018, base_z + height_z))
        crec_smooth([vl, vr, vt], yp)
        if prev_d is not None:
            pl, pr, pt = prev_d
            for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                qf = cbm.faces.new(q)
                qf.smooth = True
                qf.material_index = 1
        prev_d = (vl, vr, vt)

    # Seamlessly Welded 3D Forked V-notch Caudal Tail Fin (ZERO peduncle gap/pinch!)
    fork_pts = [
        (0.985, 0.125), (0.995, 0.095), (0.965, 0.055), (0.905, 0.018),
        (0.892, 0.0),
        (0.905, -0.018), (0.965, -0.055), (0.995, -0.095), (0.985, -0.125),
    ]
    _add_welded_caudal_fin(cbm, 0.840, 0.046, -0.038, 0.015, fork_pts, 1, crec_smooth)

    for sx in (-1.0, 1.0):
        crec_smooth(add_part_Limb(cbm, (sx * 0.032, -0.006, -0.016), (sx * 0.054, 0.030, -0.036), 0.0032, 0.0010, segments=6, mat_idx=1), 0.01)
        pec_bn = "FinPec.L" if sx > 0 else "FinPec.R"
        for pv in add_part_sphere(cbm, (sx * 0.095, 0.24, -0.062), (0.058, 0.042, 0.005), segments=10, ring_count=6, mat_idx=1):
            cvweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        crec_smooth(add_part_sphere(cbm, (sx * 0.046, 0.44, -0.088), (0.034, 0.045, 0.005), segments=10, ring_count=6, mat_idx=1), 0.44)
    crec_smooth(add_part_sphere(cbm, (0.0, 0.65, -0.078), (0.005, 0.052, 0.042), segments=10, ring_count=6, mat_idx=1), 0.65)

    for v in cbm.verts:
        if v.co.y < 0.055 and v.co.z < -0.010:
            jw = max(0.0, min(0.85, (0.055 - v.co.y) / 0.070))
            cvweights[v] = [("FishJaw", jw), ("FishHead", 1.0 - jw)]

    _apply_fish_side_uvs(cbm, y_min=-0.028, y_max=0.995, z_min=-0.135, z_max=0.228)
    cbm.verts.ensure_lookup_table()
    cbone_vmap = {bn: [] for bn in all_carp_bones}
    for v, pairs in cvweights.items():
        for bn, wval in pairs:
            if wval > 0.001 and bn in cbone_vmap:
                cbone_vmap[bn].append((v.index, wval))
    cmesh = finalize_mesh("CarpGalatamaMesh", cbm, cmats)
    for bn in all_carp_bones:
        vg = cmesh.vertex_groups.new(name=bn)
        for vidx, wval in cbone_vmap[bn]:
            vg.add([vidx], wval, "REPLACE")
    cmesh.parent = c_arm
    cmod = cmesh.modifiers.new(name="Armature", type="ARMATURE")
    cmod.object = c_arm
    _author_fish_animations(c_arm, cbnames, "carp")
    save_blend("fish/ikan_mas_galatama.blend")
    export_glb("ikan_mas_galatama.glb", animations=True)

    # 6C. Dedicated Realistic Patin Jambal (Pangasius djambal) — Silvery Shark-Catfish Silhouette!
    reset_scene()
    mp_body = make_mat("Mat_PatinSilverWet", (0.58, 0.64, 0.70), roughness=0.14, metallic=0.22)
    mp_fin = make_mat("Mat_PatinFinSlate", (0.28, 0.33, 0.38), roughness=0.20)
    pmats = [mp_body, mp_fin]

    p_arm_data = bpy.data.armatures.new("PatinArmature")
    p_arm = bpy.data.objects.new("LeleRig", p_arm_data)
    bpy.context.collection.objects.link(p_arm)
    bpy.context.view_layer.objects.active = p_arm
    bpy.ops.object.mode_set(mode="EDIT")
    peb = p_arm_data.edit_bones
    pstops = [-0.02, 0.19, 0.40, 0.60, 0.78, 0.90, 1.06]
    pbnames = ["FishHead", "FishBody1", "FishBody2", "FishTail1", "FishTail2", "FishCaudal"]
    for i, bn in enumerate(pbnames):
        b = peb.new(bn)
        b.head = Vector((0.0, pstops[i], 0.0))
        b.tail = Vector((0.0, pstops[i + 1], 0.0))
        b.align_roll(Vector((0.0, 0.0, 1.0)))
        if i > 0:
            b.parent = peb[pbnames[i - 1]]
            b.use_connect = True
    _add_fish_extra_bones(peb, (0.0, 0.03, -0.015), (0.084, 0.22, -0.048))
    all_patin_bones = pbnames + ["FishJaw", "FinPec.L", "FinPec.R"]
    bpy.ops.object.mode_set(mode="OBJECT")

    pbm = bmesh.new()
    pvweights = {}

    def prec_smooth(verts, y_override=None):
        pbm.verts.ensure_lookup_table()
        for v in verts:
            yv = v.co.y if y_override is None else y_override
            pvweights[v] = spine_weights_for_y(yv, pstops, pbnames)

    # Streamlined Pangasius torpedo loft: rounded snout, sleek arched shoulder, slender muscular caudal peduncle
    p_profile = [
        (-0.024, 0.038, 0.015, 0.012, -0.004),
        (0.012,  0.062, 0.034, 0.026, -0.002),
        (0.065,  0.076, 0.056, 0.042,  0.002),
        (0.135,  0.086, 0.078, 0.058,  0.006),
        (0.215,  0.090, 0.098, 0.072,  0.008),
        (0.300,  0.088, 0.108, 0.080,  0.007),
        (0.400,  0.080, 0.102, 0.078,  0.005),
        (0.500,  0.068, 0.090, 0.072,  0.003),
        (0.600,  0.054, 0.075, 0.060,  0.001),
        (0.700,  0.040, 0.058, 0.046,  0.000),
        (0.795,  0.026, 0.042, 0.034,  0.000),
        (0.870,  0.016, 0.032, 0.026,  0.000),
    ]
    p_rings = []
    for y_p, wx, h_top, h_bot, z_off in p_profile:
        ring = []
        for si in range(26):
            ang = (si / 26.0) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            hz = h_top if sa >= 0.0 else h_bot
            v = pbm.verts.new((ca * wx, y_p, z_off + sa * hz))
            ring.append(v)
            prec_smooth([v], y_p)
        p_rings.append(ring)

    for ri in range(len(p_rings) - 1):
        r0, r1 = p_rings[ri], p_rings[ri + 1]
        for si in range(26):
            sn = (si + 1) % 26
            f = pbm.faces.new((r0[si], r1[si], r1[sn], r0[sn]))
            f.smooth = True
            f.material_index = 0
    p_nose = pbm.verts.new((0.0, -0.030, -0.006))
    prec_smooth([p_nose], -0.02)
    for si in range(26):
        sn = (si + 1) % 26
        f = pbm.faces.new((p_nose, p_rings[0][si], p_rings[0][sn]))
        f.smooth = True
        f.material_index = 0
    p_tail = pbm.verts.new((0.0, 0.885, 0.0))
    prec_smooth([p_tail], 0.88)
    for si in range(26):
        sn = (si + 1) % 26
        f = pbm.faces.new((p_rings[-1][si], p_tail, p_rings[-1][sn]))
        f.smooth = True
        f.material_index = 0

    # Iconic Tall Shark-Like Swept Dorsal Fin (Y=0.24..0.42) + Small Adipose Fin (Y=0.71..0.79)
    pd_pts = [(0.24, 0.102, 0.018), (0.28, 0.106, 0.125), (0.33, 0.105, 0.118), (0.38, 0.100, 0.056), (0.43, 0.094, 0.012)]
    prev_pd = None
    for yp, bz, hz in pd_pts:
        vl = pbm.verts.new((-0.003, yp, bz))
        vr = pbm.verts.new((0.003, yp, bz))
        vt = pbm.verts.new((0.0, yp + 0.032, bz + hz))
        prec_smooth([vl, vr, vt], yp)
        if prev_pd is not None:
            pl, pr, pt = prev_pd
            for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                qf = pbm.faces.new(q)
                qf.smooth = True
                qf.material_index = 1
        prev_pd = (vl, vr, vt)
    # Small fleshy Adipose fin near tail
    prec_smooth(add_part_sphere(pbm, (0.0, 0.74, 0.058), (0.004, 0.034, 0.022), segments=10, ring_count=6, mat_idx=1), 0.74)

    # Long graceful Pangasius Anal Fin (Y=0.49..0.82)
    prev_pa = None
    for ai in range(10):
        u = ai / 9.0
        yp = 0.49 + 0.33 * u
        bz = -(0.072 - 0.044 * u)
        hz = 0.058 * math.sin(min(1.0, u * 1.15 + 0.12) * math.pi * 0.86)
        vl = pbm.verts.new((-0.0028, yp, bz))
        vr = pbm.verts.new((0.0028, yp, bz))
        vt = pbm.verts.new((0.0, yp + 0.016, bz - hz))
        prec_smooth([vl, vr, vt], yp)
        if prev_pa is not None:
            pl, pr, pt = prev_pa
            for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                qf = pbm.faces.new(q)
                qf.smooth = True
                qf.material_index = 1
        prev_pa = (vl, vr, vt)

    # Seamlessly Welded 3D Deeply Forked Swept Crescent Caudal Tail!
    pfork_pts = [
        (1.055, 0.132), (1.035, 0.088), (0.985, 0.046), (0.935, 0.015),
        (0.922, 0.0),
        (0.935, -0.015), (0.985, -0.046), (1.035, -0.088), (1.055, -0.132),
    ]
    _add_welded_caudal_fin(pbm, 0.870, 0.034, -0.028, 0.016, pfork_pts, 1, prec_smooth)

    # 4 Short Slender Patin Barbels + Swept Pectoral & Pelvic Fins (photorealistic eyes on UV albedo!)
    for sx in (-1.0, 1.0):
        prec_smooth(add_part_Limb(pbm, (sx * 0.048, 0.002, -0.014), (sx * 0.095, 0.065, -0.032), 0.0032, 0.0009, segments=6, mat_idx=1), 0.04)
        prec_smooth(add_part_Limb(pbm, (sx * 0.026, 0.012, -0.020), (sx * 0.048, 0.056, -0.040), 0.0024, 0.0008, segments=6, mat_idx=1), 0.04)
        pec_bn = "FinPec.L" if sx > 0 else "FinPec.R"
        for pv in add_part_Limb(pbm, (sx * 0.084, 0.22, -0.048), (sx * 0.195, 0.34, -0.082), 0.007, 0.002, segments=8, mat_idx=1):
            pvweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        for pv in add_part_sphere(pbm, (sx * 0.138, 0.30, -0.066), (0.058, 0.042, 0.005), segments=10, ring_count=6, mat_idx=1):
            pvweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        prec_smooth(add_part_sphere(pbm, (sx * 0.046, 0.42, -0.076), (0.028, 0.044, 0.005), segments=10, ring_count=6, mat_idx=1), 0.42)

    for v in pbm.verts:
        if v.co.y < 0.055 and v.co.z < -0.008:
            jw = max(0.0, min(0.85, (0.055 - v.co.y) / 0.070))
            pvweights[v] = [("FishJaw", jw), ("FishHead", 1.0 - jw)]

    _apply_fish_side_uvs(pbm, y_min=-0.030, y_max=1.055, z_min=-0.135, z_max=0.228)
    pbm.verts.ensure_lookup_table()
    pbone_vmap = {bn: [] for bn in all_patin_bones}
    for v, pairs in pvweights.items():
        for bn, wval in pairs:
            if wval > 0.001 and bn in pbone_vmap:
                pbone_vmap[bn].append((v.index, wval))
    pmesh = finalize_mesh("PatinGalatamaMesh", pbm, pmats)
    for bn in all_patin_bones:
        vg = pmesh.vertex_groups.new(name=bn)
        for vidx, wval in pbone_vmap[bn]:
            vg.add([vidx], wval, "REPLACE")
    pmesh.parent = p_arm
    pmod = pmesh.modifiers.new(name="Armature", type="ARMATURE")
    pmod.object = p_arm
    _author_fish_animations(p_arm, pbnames, "patin")
    save_blend("fish/patin_jambal.blend")
    export_glb("patin_jambal.glb", animations=True)

    # 6D. Dedicated Realistic Bawal Merah Monster (Piaractus brachypomus / Red-Bellied Pacu)
    reset_scene()
    mb_body = make_mat("Mat_BawalBodyWet", (0.36, 0.39, 0.43), roughness=0.15, metallic=0.18)
    mb_fin = make_mat("Mat_BawalFinCrimson", (0.76, 0.16, 0.11), roughness=0.22)
    bmats = [mb_body, mb_fin]

    b_arm_data = bpy.data.armatures.new("BawalArmature")
    b_arm = bpy.data.objects.new("LeleRig", b_arm_data)
    bpy.context.collection.objects.link(b_arm)
    bpy.context.view_layer.objects.active = b_arm
    bpy.ops.object.mode_set(mode="EDIT")
    beb = b_arm_data.edit_bones
    bstops = [-0.02, 0.16, 0.36, 0.56, 0.72, 0.90]
    bbnames = ["FishHead", "FishBody1", "FishBody2", "FishTail1", "FishCaudal"]
    for i, bn in enumerate(bbnames):
        b = beb.new(bn)
        b.head = Vector((0.0, bstops[i], 0.0))
        b.tail = Vector((0.0, bstops[i + 1], 0.0))
        b.align_roll(Vector((0.0, 0.0, 1.0)))
        if i > 0:
            b.parent = beb[bbnames[i - 1]]
            b.use_connect = True
    _add_fish_extra_bones(beb, (0.0, 0.03, -0.022), (0.070, 0.22, -0.096))
    all_bawal_bones = bbnames + ["FishJaw", "FinPec.L", "FinPec.R"]
    bpy.ops.object.mode_set(mode="OBJECT")

    bbm = bmesh.new()
    bvweights = {}

    def brec_smooth(verts, y_override=None):
        bbm.verts.ensure_lookup_table()
        for v in verts:
            yv = v.co.y if y_override is None else y_override
            bvweights[v] = spine_weights_for_y(yv, bstops, bbnames)

    # Tall, laterally-compressed discoid/rhomboid Pacu body with deep crimson keel!
    b_profile = [
        (-0.018, 0.026, 0.028, 0.024, -0.002),
        (0.018,  0.044, 0.064, 0.056,  0.000),
        (0.075,  0.056, 0.108, 0.098,  0.004),
        (0.155,  0.066, 0.156, 0.146,  0.006),
        (0.255,  0.072, 0.194, 0.184,  0.006),
        (0.365,  0.070, 0.206, 0.194,  0.004),
        (0.475,  0.060, 0.184, 0.174,  0.002),
        (0.575,  0.046, 0.136, 0.132,  0.001),
        (0.660,  0.032, 0.084, 0.082,  0.000),
        (0.735,  0.020, 0.054, 0.050,  0.000),
        (0.780,  0.014, 0.048, 0.044,  0.000),
    ]
    b_rings = []
    for y_p, wx, h_top, h_bot, z_off in b_profile:
        ring = []
        for si in range(26):
            ang = (si / 26.0) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            hz = h_top if sa >= 0.0 else h_bot
            # Slightly sharpen ventral belly keel like real Bawal / Pacu
            sharp_x = wx * (0.76 if sa < -0.55 else 1.0)
            v = bbm.verts.new((ca * sharp_x, y_p, z_off + sa * hz))
            ring.append(v)
            brec_smooth([v], y_p)
        b_rings.append(ring)

    for ri in range(len(b_rings) - 1):
        r0, r1 = b_rings[ri], b_rings[ri + 1]
        for si in range(26):
            sn = (si + 1) % 26
            f = bbm.faces.new((r0[si], r1[si], r1[sn], r0[sn]))
            f.smooth = True
            f.material_index = 0
    b_nose = bbm.verts.new((0.0, -0.024, -0.002))
    brec_smooth([b_nose], -0.02)
    for si in range(26):
        sn = (si + 1) % 26
        f = bbm.faces.new((b_nose, b_rings[0][si], b_rings[0][sn]))
        f.smooth = True
        f.material_index = 0
    b_tail = bbm.verts.new((0.0, 0.792, 0.0))
    brec_smooth([b_tail], 0.79)
    for si in range(26):
        sn = (si + 1) % 26
        f = bbm.faces.new((b_rings[-1][si], b_tail, b_rings[-1][sn]))
        f.smooth = True
        f.material_index = 0

    # High-Set Pacu Dorsal Fin (Y=0.35..0.55) + Small Adipose Fin + Broad Crimson Anal Fin (Y=0.45..0.72)
    bd_pts = [(0.35, 0.200, 0.022), (0.39, 0.198, 0.095), (0.45, 0.184, 0.088), (0.51, 0.160, 0.058), (0.56, 0.135, 0.016)]
    prev_bd = None
    for yp, bz, hz in bd_pts:
        vl = bbm.verts.new((-0.003, yp, bz))
        vr = bbm.verts.new((0.003, yp, bz))
        vt = bbm.verts.new((0.0, yp + 0.024, bz + hz))
        brec_smooth([vl, vr, vt], yp)
        if prev_bd is not None:
            pl, pr, pt = prev_bd
            for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                qf = bbm.faces.new(q)
                qf.smooth = True
                qf.material_index = 1
        prev_bd = (vl, vr, vt)
    brec_smooth(add_part_sphere(bbm, (0.0, 0.65, 0.088), (0.004, 0.024, 0.018), segments=8, ring_count=6, mat_idx=1), 0.65)

    ba_pts = [(0.45, -0.172, 0.020), (0.50, -0.158, 0.086), (0.57, -0.128, 0.072), (0.65, -0.086, 0.048), (0.71, -0.054, 0.014)]
    prev_ba = None
    for yp, bz, hz in ba_pts:
        vl = bbm.verts.new((-0.003, yp, bz))
        vr = bbm.verts.new((0.003, yp, bz))
        vt = bbm.verts.new((0.0, yp + 0.022, bz - hz))
        brec_smooth([vl, vr, vt], yp)
        if prev_ba is not None:
            pl, pr, pt = prev_ba
            for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                qf = bbm.faces.new(q)
                qf.smooth = True
                qf.material_index = 1
        prev_ba = (vl, vr, vt)

    # Seamlessly Welded 3D Broad Strong Notched Caudal Tail Fin!
    bfork_pts = [
        (0.920, 0.132), (0.932, 0.092), (0.910, 0.048), (0.872, 0.016),
        (0.862, 0.0),
        (0.872, -0.016), (0.910, -0.048), (0.932, -0.092), (0.920, -0.132),
    ]
    _add_welded_caudal_fin(bbm, 0.780, 0.048, -0.044, 0.014, bfork_pts, 1, brec_smooth)

    # Crimson Pectoral & Pelvic Fins (Zero Barbels, photorealistic eyes on UV albedo!)
    for sx in (-1.0, 1.0):
        pec_bn = "FinPec.L" if sx > 0 else "FinPec.R"
        for pv in add_part_sphere(bbm, (sx * 0.072, 0.22, -0.096), (0.054, 0.044, 0.005), segments=10, ring_count=6, mat_idx=1):
            bvweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
        brec_smooth(add_part_sphere(bbm, (sx * 0.036, 0.36, -0.172), (0.026, 0.044, 0.005), segments=10, ring_count=6, mat_idx=1), 0.36)

    for v in bbm.verts:
        if v.co.y < 0.055 and v.co.z < -0.010:
            jw = max(0.0, min(0.85, (0.055 - v.co.y) / 0.070))
            bvweights[v] = [("FishJaw", jw), ("FishHead", 1.0 - jw)]

    _apply_fish_side_uvs(bbm, y_min=-0.024, y_max=0.932, z_min=-0.240, z_max=0.292)
    bbm.verts.ensure_lookup_table()
    bbone_vmap = {bn: [] for bn in all_bawal_bones}
    for v, pairs in bvweights.items():
        for bn, wval in pairs:
            if wval > 0.001 and bn in bbone_vmap:
                bbone_vmap[bn].append((v.index, wval))
    bmesh_obj = finalize_mesh("BawalGalatamaMesh", bbm, bmats)
    for bn in all_bawal_bones:
        vg = bmesh_obj.vertex_groups.new(name=bn)
        for vidx, wval in bbone_vmap[bn]:
            vg.add([vidx], wval, "REPLACE")
    bmesh_obj.parent = b_arm
    bmod = bmesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    bmod.object = b_arm
    _author_fish_animations(b_arm, bbnames, "bawal")
    save_blend("fish/bawal_merah.blend")
    export_glb("bawal_merah.glb", animations=True)

    # ==========================================================================
    # V1.1 SPECIES #5, #6, #7: GURAME SOANG, NILA MERAH BANGKOK, ARAPAIMA GIGAS
    # ==========================================================================
    def build_v11_species(sp_key, glb_name, mesh_name, profile, dorsal_pts, anal_pts, caudal_pts, body_col, fin_col, has_feelers=False):
        reset_scene()
        m_body = make_mat(f"Mat_{sp_key}_Body", body_col, roughness=0.22, metallic=0.14)
        m_fin = make_mat(f"Mat_{sp_key}_Fin", fin_col, roughness=0.32, metallic=0.06)
        mats = [m_body, m_fin]

        y_min = profile[0][0]
        y_end = profile[-1][0]
        y_span = y_end - y_min
        stops = [y_min + y_span * f for f in (0.0, 0.18, 0.36, 0.56, 0.76, 0.94, 1.15)]
        bnames = ["FishHead", "FishBody1", "FishBody2", "FishBody3", "FishTail1", "FishTail2"]
        arm_d = bpy.data.armatures.new(f"{sp_key}Arm")
        arm_o = bpy.data.objects.new(f"{sp_key}Rig", arm_d)
        bpy.context.collection.objects.link(arm_o)
        bpy.context.view_layer.objects.active = arm_o
        bpy.ops.object.mode_set(mode="EDIT")
        eb = arm_d.edit_bones
        prev_b = None
        for i, bn in enumerate(bnames):
            b = eb.new(bn)
            b.head = Vector((0, stops[i], 0))
            b.tail = Vector((0, stops[i + 1], 0))
            if prev_b:
                b.parent = prev_b
            b.align_roll(Vector((0, 0, 1)))
            prev_b = b
        jaw_b = eb.new("FishJaw")
        jaw_b.head = Vector((0, y_min + y_span * 0.08, -0.02))
        jaw_b.tail = Vector((0, y_min - 0.01, -0.025))
        jaw_b.parent = eb["FishHead"]
        jaw_b.align_roll(Vector((0, 0, 1)))
        for sx, sname in ((1.0, "FinPec.L"), (-1.0, "FinPec.R")):
            fb = eb.new(sname)
            fb.head = Vector((sx * profile[2][1], profile[2][0], -profile[2][3] * 0.5))
            fb.tail = Vector((sx * (profile[2][1] + 0.06), profile[2][0] + 0.06, -profile[2][3] * 0.65))
            fb.parent = eb["FishBody1"]
            fb.align_roll(Vector((0, 0, 1)))
        bpy.ops.object.mode_set(mode="OBJECT")
        all_bones = bnames + ["FishJaw", "FinPec.L", "FinPec.R"]

        fbm = bmesh.new()
        vweights = {}
        def rec(verts, y_ov=None):
            fbm.verts.ensure_lookup_table()
            for v in verts:
                yv = v.co.y if y_ov is None else y_ov
                vweights[v] = spine_weights_for_y(yv, stops, bnames)

        rings = []
        for yp, wx, ht, hb, zo in profile:
            ring = []
            for si in range(26):
                ang = (si / 26.0) * math.tau
                ca, sa = math.cos(ang), math.sin(ang)
                hz = ht if sa >= 0.0 else hb
                v = fbm.verts.new((ca * wx, yp, zo + sa * hz))
                ring.append(v)
                rec([v], yp)
            rings.append(ring)
        for ri in range(len(rings) - 1):
            r0, r1 = rings[ri], rings[ri + 1]
            for si in range(26):
                sn = (si + 1) % 26
                f = fbm.faces.new((r0[si], r1[si], r1[sn], r0[sn]))
                f.smooth = True
                f.material_index = 0
        nose_v = fbm.verts.new((0.0, y_min - 0.012, profile[0][4]))
        rec([nose_v], y_min)
        for si in range(26):
            sn = (si + 1) % 26
            f = fbm.faces.new((nose_v, rings[0][si], rings[0][sn]))
            f.smooth = True
            f.material_index = 0
        tail_v = fbm.verts.new((0.0, y_end + 0.012, profile[-1][4]))
        rec([tail_v], y_end)
        for si in range(26):
            sn = (si + 1) % 26
            f = fbm.faces.new((rings[-1][si], tail_v, rings[-1][sn]))
            f.smooth = True
            f.material_index = 0

        # Dorsal fin
        prev_d = None
        for yp, bz, hz in dorsal_pts:
            vl = fbm.verts.new((-0.003, yp, bz))
            vr = fbm.verts.new((0.003, yp, bz))
            vt = fbm.verts.new((0.0, yp + 0.020, bz + hz))
            rec([vl, vr, vt], yp)
            if prev_d is not None:
                pl, pr, pt = prev_d
                for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                    qf = fbm.faces.new(q)
                    qf.smooth = True
                    qf.material_index = 1
            prev_d = (vl, vr, vt)

        # Anal fin
        prev_a = None
        for yp, bz, hz in anal_pts:
            vl = fbm.verts.new((-0.003, yp, bz))
            vr = fbm.verts.new((0.003, yp, bz))
            vt = fbm.verts.new((0.0, yp + 0.018, bz - hz))
            rec([vl, vr, vt], yp)
            if prev_a is not None:
                pl, pr, pt = prev_a
                for q in ((pl, vl, vt, pt), (vr, pr, pt, vt)):
                    qf = fbm.faces.new(q)
                    qf.smooth = True
                    qf.material_index = 1
            prev_a = (vl, vr, vt)

        # Welded caudal fin
        _add_welded_caudal_fin(fbm, y_end, profile[-1][2], -profile[-1][3], profile[-1][1], caudal_pts, 1, rec)

        # Pectoral & Pelvic fins (+ iconic Gurame filamentous ventral feelers!)
        for sx in (-1.0, 1.0):
            pec_bn = "FinPec.L" if sx > 0 else "FinPec.R"
            for pv in add_part_sphere(fbm, (sx * (profile[2][1] + 0.020), profile[2][0] + 0.03, -profile[2][3] * 0.55), (0.048, 0.038, 0.005), segments=10, ring_count=6, mat_idx=1):
                vweights[pv] = [(pec_bn, 0.85), ("FishBody1", 0.15)]
            if has_feelers:
                # Iconic long trailing Gurame pelvic feeler rays
                f0 = (sx * 0.020, profile[2][0] + 0.02, -profile[2][3] * 0.92)
                f1 = (sx * 0.028, profile[4][0], -profile[4][3] * 1.05)
                f2 = (sx * 0.022, profile[6][0] + 0.08, -profile[6][3] * 1.15)
                rec(add_part_Limb(fbm, f0, f1, 0.0045, 0.0032, segments=6, mat_idx=1), profile[3][0])
                rec(add_part_Limb(fbm, f1, f2, 0.0032, 0.0018, segments=6, mat_idx=1), profile[5][0])
            else:
                rec(add_part_sphere(fbm, (sx * 0.026, profile[3][0], -profile[3][3] * 0.92), (0.022, 0.038, 0.005), segments=8, ring_count=6, mat_idx=1), profile[3][0])

        for v in fbm.verts:
            if v.co.y < y_min + y_span * 0.10 and v.co.z < -0.010:
                jw = max(0.0, min(0.85, (y_min + y_span * 0.10 - v.co.y) / max(0.04, y_span * 0.10)))
                vweights[v] = [("FishJaw", jw), ("FishHead", 1.0 - jw)]

        c_ymax = max(p[0] for p in caudal_pts)
        z_hi = max(p[2] + p[4] for p in profile) + 0.095
        z_lo = -max(p[3] - p[4] for p in profile) - 0.090
        _apply_fish_side_uvs(fbm, y_min=y_min - 0.012, y_max=c_ymax, z_min=z_lo, z_max=z_hi)
        fbm.verts.ensure_lookup_table()
        bvmap = {bn: [] for bn in all_bones}
        for v, pairs in vweights.items():
            for bn, wval in pairs:
                if wval > 0.001 and bn in bvmap:
                    bvmap[bn].append((v.index, wval))
        m_obj = finalize_mesh(mesh_name, fbm, mats)
        for bn in all_bones:
            vg = m_obj.vertex_groups.new(name=bn)
            for vidx, wval in bvmap[bn]:
                vg.add([vidx], wval, "REPLACE")
        m_obj.parent = arm_o
        md = m_obj.modifiers.new(name="Armature", type="ARMATURE")
        md.object = arm_o
        _author_fish_animations(arm_o, bnames, sp_key)
        save_blend(f"fish/{glb_name.replace('.glb', '.blend')}")
        export_glb(glb_name, animations=True)

    # 5. GURAME SOANG (Deep tall oval Gourami body + rounded paddle tail + long pelvic feelers!)
    build_v11_species(
        "gurame", "fish_gurame.glb", "GurameSoangMesh",
        profile=[
            (-0.020, 0.028, 0.032, 0.026,  0.004),
            ( 0.035, 0.052, 0.088, 0.072,  0.004),
            ( 0.125, 0.066, 0.146, 0.132,  0.006),
            ( 0.245, 0.072, 0.184, 0.172,  0.006),
            ( 0.375, 0.068, 0.188, 0.178,  0.004),
            ( 0.495, 0.056, 0.162, 0.156,  0.002),
            ( 0.600, 0.042, 0.112, 0.108,  0.000),
            ( 0.690, 0.026, 0.066, 0.064,  0.000),
            ( 0.750, 0.016, 0.054, 0.052,  0.000),
        ],
        dorsal_pts=[(0.30, 0.184, 0.022), (0.38, 0.186, 0.078), (0.48, 0.164, 0.086), (0.58, 0.118, 0.066), (0.66, 0.078, 0.020)],
        anal_pts=[(0.26, -0.170, 0.024), (0.38, -0.176, 0.078), (0.50, -0.152, 0.084), (0.62, -0.100, 0.058), (0.70, -0.062, 0.018)],
        caudal_pts=[(0.865, 0.105), (0.892, 0.068), (0.902, 0.028), (0.905, 0.0), (0.902, -0.028), (0.892, -0.068), (0.865, -0.105)],
        body_col=(0.48, 0.44, 0.32), fin_col=(0.30, 0.28, 0.22), has_feelers=True,
    )

    # 6. NILA MERAH BANGKOK (Vibrant coral-red tilapia with long spiny dorsal fin & fan tail!)
    build_v11_species(
        "nila", "fish_nila.glb", "NilaMerahMesh",
        profile=[
            (-0.018, 0.024, 0.026, 0.024,  0.000),
            ( 0.032, 0.046, 0.074, 0.062,  0.002),
            ( 0.115, 0.058, 0.122, 0.104,  0.004),
            ( 0.225, 0.062, 0.146, 0.128,  0.004),
            ( 0.345, 0.058, 0.144, 0.126,  0.002),
            ( 0.460, 0.048, 0.118, 0.104,  0.001),
            ( 0.560, 0.034, 0.080, 0.072,  0.000),
            ( 0.640, 0.022, 0.052, 0.048,  0.000),
            ( 0.700, 0.014, 0.046, 0.042,  0.000),
        ],
        dorsal_pts=[(0.14, 0.126, 0.026), (0.24, 0.146, 0.066), (0.36, 0.142, 0.068), (0.48, 0.112, 0.062), (0.58, 0.074, 0.022)],
        anal_pts=[(0.38, -0.120, 0.022), (0.46, -0.102, 0.064), (0.54, -0.078, 0.056), (0.61, -0.054, 0.016)],
        caudal_pts=[(0.835, 0.104), (0.852, 0.064), (0.844, 0.024), (0.838, 0.0), (0.844, -0.024), (0.852, -0.064), (0.835, -0.104)],
        body_col=(0.90, 0.36, 0.22), fin_col=(0.82, 0.26, 0.18), has_feelers=False,
    )

    # 7. ARAPAIMA GIGAS (Prehistoric Amazon Event Giant — long armored torpedo + crimson rear fins!)
    build_v11_species(
        "arapaima", "fish_arapaima.glb", "ArapaimaGigasMesh",
        profile=[
            (-0.040, 0.068, 0.032, 0.028, -0.004),
            ( 0.060, 0.096, 0.064, 0.058,  0.000),
            ( 0.210, 0.114, 0.098, 0.092,  0.004),
            ( 0.420, 0.122, 0.118, 0.112,  0.006),
            ( 0.660, 0.118, 0.120, 0.114,  0.004),
            ( 0.890, 0.104, 0.110, 0.106,  0.002),
            ( 1.080, 0.082, 0.092, 0.088,  0.000),
            ( 1.240, 0.052, 0.068, 0.064,  0.000),
            ( 1.340, 0.028, 0.054, 0.052,  0.000),
        ],
        dorsal_pts=[(0.86, 0.108, 0.018), (0.98, 0.100, 0.062), (1.12, 0.084, 0.066), (1.24, 0.066, 0.050), (1.32, 0.054, 0.018)],
        anal_pts=[(0.88, -0.104, 0.018), (1.00, -0.094, 0.062), (1.14, -0.078, 0.064), (1.26, -0.060, 0.048), (1.32, -0.050, 0.016)],
        caudal_pts=[(1.460, 0.094), (1.495, 0.058), (1.508, 0.022), (1.512, 0.0), (1.508, -0.022), (1.495, -0.058), (1.460, -0.094)],
        body_col=(0.46, 0.48, 0.36), fin_col=(0.74, 0.16, 0.14), has_feelers=False,
    )


def _author_fish_animations(arm_obj, bnames, species_style="lele"):
    # Species-specific propagating ichthyoid traveling-wave S-curve animations!
    style_cfg = {
        "lele":  {"cruise": [4.0, 7.0, 11.5, 16.5, 22.0, 27.0], "fight": [15.0, 14.0, 19.0, 25.0, 31.0, 36.0], "phase_lag": 0.78, "head_pitch": 7.5},
        "carp":  {"cruise": [2.8, 4.5,  8.0, 13.5, 19.0, 23.0], "fight": [12.0, 11.0, 16.0, 22.0, 28.0, 33.0], "phase_lag": 0.68, "head_pitch": 5.0},
        "patin": {"cruise": [2.4, 4.0,  7.5, 14.0, 21.0, 28.0], "fight": [11.0, 13.0, 20.0, 28.0, 34.0, 40.0], "phase_lag": 0.62, "head_pitch": 4.2},
        "bawal": {"cruise": [3.5, 5.8,  9.5, 15.0, 20.0, 24.0], "fight": [19.0, 16.0, 22.0, 26.0, 30.0, 34.0], "phase_lag": 0.88, "head_pitch": 9.0},
        "gurame": {"cruise": [2.6, 4.4, 7.6, 12.2, 17.5, 21.5], "fight": [14.0, 13.0, 18.0, 23.0, 27.0, 32.0], "phase_lag": 0.74, "head_pitch": 6.0},
        "nila":   {"cruise": [3.4, 6.0, 10.0, 15.5, 21.0, 26.0], "fight": [17.0, 15.0, 21.0, 27.0, 32.0, 36.0], "phase_lag": 0.82, "head_pitch": 7.2},
        "arapaima": {"cruise": [1.8, 3.2, 6.2, 10.5, 15.5, 20.5], "fight": [10.0, 12.0, 17.5, 24.0, 30.0, 36.0], "phase_lag": 0.56, "head_pitch": 3.8},
    }.get(species_style, {"cruise": [3.5, 5.5, 9.0, 14.0, 19.0, 24.0], "fight": [14.0, 12.0, 17.0, 23.0, 28.0, 34.0], "phase_lag": 0.72, "head_pitch": 5.5})

    # 1. swim_cruise (24-frame seamless sinusoidal wave traveling head -> caudal fin)
    _new_action(arm_obj, "swim_cruise")
    amps_cruise = style_cfg["cruise"]
    lag = style_cfg["phase_lag"]
    for f in range(1, 25):
        ph = ((f - 1) / 24.0) * math.tau
        pose = {}
        for bi, bn in enumerate(bnames):
            amp = amps_cruise[min(bi, len(amps_cruise) - 1)]
            yaw = amp * math.sin(ph - bi * lag)
            if bi == 0:
                yaw = -amps_cruise[0] * math.sin(ph + 0.35)
            pose[bn] = (0.0, 0.0, yaw)
        if "FishJaw" in arm_obj.pose.bones:
            pose["FishJaw"] = (3.5 * math.sin(ph), 0.0, 0.0)
        if "FinPec.L" in arm_obj.pose.bones:
            pose["FinPec.L"] = (0.0, 6.0 * math.sin(ph), 14.0 * math.sin(ph + 0.5))
            pose["FinPec.R"] = (0.0, -6.0 * math.sin(ph), -14.0 * math.sin(ph + 0.5))
        _key_pose(arm_obj, f, pose)
    _push_action_to_nla(arm_obj, "swim_cruise", 24)

    # 2. fight_mouth (16-frame species-specific mouth-hooked headshake & tail thrust)
    _new_action(arm_obj, "fight_mouth")
    amps_fight = style_cfg["fight"]
    hpitch = style_cfg["head_pitch"]
    for f in range(1, 17):
        ph = ((f - 1) / 16.0) * math.tau
        pose = {}
        for bi, bn in enumerate(bnames):
            amp = amps_fight[min(bi, len(amps_fight) - 1)]
            yaw = amp * math.sin(ph - bi * (lag + 0.10))
            roll = (9.5 if species_style == "bawal" and bi == 0 else (7.0 if bi == 0 else 4.2)) * math.cos(ph - bi * 0.5)
            pitch = (hpitch * math.sin(ph * 2.0)) if bi == 0 else (2.5 * math.sin(ph) if species_style == "lele" and bi == 1 else 0.0)
            pose[bn] = (pitch, roll, yaw)
        if "FishJaw" in arm_obj.pose.bones:
            pose["FishJaw"] = (9.0 * (0.5 + 0.5 * math.sin(ph)), 0.0, 0.0)
        if "FinPec.L" in arm_obj.pose.bones:
            pose["FinPec.L"] = (0.0, 12.0 * math.sin(ph), 22.0 * math.cos(ph))
            pose["FinPec.R"] = (0.0, -12.0 * math.sin(ph), -22.0 * math.cos(ph))
        _key_pose(arm_obj, f, pose)
    _push_action_to_nla(arm_obj, "fight_mouth", 16)

    # 3. fight_foul (18-frame awkward C-curved sideways rolling struggle when foul-hooked!)
    _new_action(arm_obj, "fight_foul")
    for f in range(1, 19):
        ph = ((f - 1) / 18.0) * math.tau
        pose = {}
        for bi, bn in enumerate(bnames):
            c_bend = (14.0 + bi * 3.5) * math.sin(ph)
            roll = 22.0 * math.cos(ph - bi * 0.3)
            pose[bn] = (8.0 * math.sin(ph + bi), roll, c_bend)
        if "FinPec.L" in arm_obj.pose.bones:
            pose["FinPec.L"] = (0.0, 14.0 * math.sin(ph), 20.0 * math.sin(ph))
            pose["FinPec.R"] = (0.0, -14.0 * math.sin(ph), -20.0 * math.sin(ph))
        _key_pose(arm_obj, f, pose)
    _push_action_to_nla(arm_obj, "fight_foul", 18)

    # 4. net_scoop_thrash (20-frame energetic surface splash arch as angler scoops fish into landing net!)
    _new_action(arm_obj, "net_scoop_thrash")
    for f in range(1, 21):
        u = (f - 1) / 19.0
        ph = u * math.tau * 2.0
        damp = 1.0 - 0.55 * u
        pose = {}
        for bi, bn in enumerate(bnames):
            yaw = (18.0 + bi * 4.5) * damp * math.sin(ph - bi * 0.7)
            arch = (9.0 - bi * 2.0) * damp * math.cos(ph * 0.5)
            pose[bn] = (arch, 10.0 * damp * math.sin(ph), yaw)
        if "FishJaw" in arm_obj.pose.bones:
            pose["FishJaw"] = (11.0 * damp * (0.5 + 0.5 * math.sin(ph)), 0.0, 0.0)
        _key_pose(arm_obj, f, pose)
    _push_action_to_nla(arm_obj, "net_scoop_thrash", 20)

    # 5. weigh_present (36-frame calm living gill/jaw breathing & gentle pectoral/tail poise inside wet weigh cradle)
    _new_action(arm_obj, "weigh_present")
    for f in (1, 10, 19, 28, 36):
        ph = ((f - 1) / 35.0) * math.tau
        pose = {}
        for bi, bn in enumerate(bnames):
            pose[bn] = (1.8 * math.sin(ph) if bi == 0 else 0.0, 1.5 * math.cos(ph), (2.0 + bi * 2.2) * math.sin(ph - bi * 0.5))
        if "FishJaw" in arm_obj.pose.bones:
            pose["FishJaw"] = (10.5 * (0.5 + 0.5 * math.sin(ph)), 0.0, 0.0)
        if "FinPec.L" in arm_obj.pose.bones:
            pose["FinPec.L"] = (0.0, 5.0 * math.sin(ph), 10.0 * math.sin(ph))
            pose["FinPec.R"] = (0.0, -5.0 * math.sin(ph), -10.0 * math.sin(ph))
        _key_pose(arm_obj, f, pose)
    _push_action_to_nla(arm_obj, "weigh_present", 36)


# ==============================================================================
# 7. SCENE A: CLOSE-UP BAIT MIXING TABLE, DYNAMIC DOUGH & HOOK BAITING STAGE
# ==============================================================================
def build_bait_prep_and_venue_extras():
    # 7A. Bait Preparation Table + Stoneware Mixing Bowl + Multi-Lobe Dough + Close-Up Hook & Hands
    reset_scene()
    m_table = make_mat("Mat_PrepTableTeak", (0.52, 0.34, 0.18), roughness=0.72)
    m_bowl = make_mat("Mat_PrepStoneBowl", (0.64, 0.61, 0.56), roughness=0.62)
    m_dough = make_mat("Mat_BaitDoughDynamic", (0.72, 0.52, 0.24), roughness=0.58)
    m_grain = make_mat("Mat_BaitGrainDynamic", (0.86, 0.68, 0.20), roughness=0.48)
    m_glass = make_mat("Mat_EssenBottle", (0.28, 0.18, 0.08), roughness=0.14, alpha=0.88)
    m_cap_b = make_mat("Mat_EssenCapBlue", (0.10, 0.42, 0.82), roughness=0.35)
    m_label = make_mat("Mat_EssenLabel", (0.94, 0.88, 0.72), roughness=0.65)
    m_hook = make_mat("Mat_GalatamaHookSteel", (0.84, 0.87, 0.90), roughness=0.16, metallic=0.96)
    m_line = make_mat("Mat_HookLeaderLine", (0.88, 0.95, 1.0), roughness=0.12, alpha=0.72)
    m_skin = make_mat("Mat_AnglerHandSkin", (0.48, 0.245, 0.128), roughness=0.54)
    m_cup = make_mat("Mat_WaterCup", (0.72, 0.86, 0.94), roughness=0.16, alpha=0.58)
    m_box = make_mat("Mat_BgTackleBox", (0.12, 0.13, 0.15), roughness=0.70)
    m_amber = make_mat("Mat_EssenLiquidAmber", (0.84, 0.48, 0.08), roughness=0.12, alpha=0.88)
    m_pandan = make_mat("Mat_EssenPandanVial", (0.16, 0.56, 0.24), roughness=0.16, alpha=0.86)
    m_gold_cap = make_mat("Mat_VialCapGold", (0.85, 0.68, 0.22), roughness=0.28, metallic=0.72)
    m_saucer = make_mat("Mat_CeramicSaucer", (0.90, 0.88, 0.83), roughness=0.34)
    m_water_in = make_mat("Mat_CupWater", (0.64, 0.85, 0.96), roughness=0.08, alpha=0.72)
    m_cuff = make_mat("Mat_SleeveCuff", (0.10, 0.11, 0.14), roughness=0.74)
    m_cuff_red = make_mat("Mat_SleeveTrimRed", (0.82, 0.14, 0.15), roughness=0.56)

    # 1. Wooden Tackle Table + Background Props (Bowl centered at origin (0, 0, 0))
    bm_tbl = bmesh.new()
    add_part_box(bm_tbl, (0.0, 0.05, -0.025), (1.15, 0.74, 0.05), mat_idx=0)
    # Subtle plank grooves
    for py in (-0.20, 0.0, 0.20):
        add_part_box(bm_tbl, (0.0, py, 0.001), (1.14, 0.005, 0.003), mat_idx=3)
    # Stoneware Mixing Bowl (outer wall + recessed inner basin)
    segs = 24
    for i in range(segs):
        a0 = (i / segs) * math.tau
        a1 = ((i + 1) / segs) * math.tau
        ma = (a0 + a1) * 0.5
        # Sloped thick stoneware bowl wall
        cx, cy = math.cos(ma) * 0.145, math.sin(ma) * 0.145
        add_part_box(bm_tbl, (cx, cy, 0.058), (0.042, 0.024, 0.118), rot_euler=(0.24 * math.sin(ma), -0.24 * math.cos(ma), ma), mat_idx=1)
    add_part_Limb(bm_tbl, (0, 0, 0.0), (0, 0, 0.016), 0.122, 0.128, segments=22, mat_idx=1)

    finalize_mesh("PrepTableAndBowl", bm_tbl, [m_table, m_bowl, m_glass, m_cap_b, m_label, m_cup, m_box])
    bm_tbl = bmesh.new()
    # 1) Essen Lele Glass Dropper Bottle + Amber Liquid + Blue Cap + Dropper Bulb (framed upper-left of bowl!)
    ex, ey = -0.195, 0.135
    add_part_Limb(bm_tbl, (ex, ey, 0.0), (ex, ey, 0.104), 0.029, 0.029, segments=18, mat_idx=2)
    add_part_Limb(bm_tbl, (ex, ey, 0.006), (ex, ey, 0.086), 0.025, 0.025, segments=16, mat_idx=7) # Amber Essen inside
    add_part_Limb(bm_tbl, (ex, ey, 0.104), (ex, ey, 0.132), 0.029, 0.013, segments=18, mat_idx=2)
    add_part_Limb(bm_tbl, (ex, ey, 0.132), (ex, ey, 0.154), 0.015, 0.014, segments=14, mat_idx=3)
    add_part_Limb(bm_tbl, (ex, ey, 0.154), (ex, ey, 0.174), 0.009, 0.007, segments=12, mat_idx=6) # Rubber dropper pipette bulb
    add_part_Limb(bm_tbl, (ex, ey, 0.026), (ex, ey, 0.082), 0.0298, 0.0298, segments=18, mat_idx=4)

    # 2) Green Pandan Oplosan Glass Vial + Gold Cap beside Essen Lele
    px, py = -0.132, 0.195
    add_part_Limb(bm_tbl, (px, py, 0.0), (px, py, 0.078), 0.021, 0.021, segments=16, mat_idx=8)
    add_part_Limb(bm_tbl, (px, py, 0.078), (px, py, 0.096), 0.021, 0.011, segments=16, mat_idx=8)
    add_part_Limb(bm_tbl, (px, py, 0.096), (px, py, 0.114), 0.012, 0.012, segments=14, mat_idx=9)
    add_part_Limb(bm_tbl, (px, py, 0.020), (px, py, 0.062), 0.0218, 0.0218, segments=16, mat_idx=4)

    # 3) Ceramic Pellet Saucer + Raw Pelet & Corn Heap (framed lower-left of bowl!)
    sx, sy = -0.185, -0.115
    add_part_Limb(bm_tbl, (sx, sy, 0.0), (sx, sy, 0.012), 0.052, 0.064, segments=20, mat_idx=10)
    add_part_Limb(bm_tbl, (sx, sy, 0.012), (sx, sy, 0.022), 0.064, 0.068, segments=20, mat_idx=10)
    for gi in range(18):
        ga = gi * 1.25
        gr = 0.010 + (gi % 4) * 0.011
        add_part_sphere(bm_tbl, (sx + math.cos(ga) * gr, sy + math.sin(ga) * gr, 0.018 + (gi % 3) * 0.004), (0.009, 0.008, 0.006), segments=10, ring_count=6, mat_idx=12)

    # 4) Measuring Water Cup with Clear Water Level & Measuring Spoon (framed right of bowl!)
    wx, wy = 0.195, 0.125
    add_part_Limb(bm_tbl, (wx, wy, 0.0), (wx, wy, 0.102), 0.034, 0.042, segments=18, mat_idx=5)
    add_part_Limb(bm_tbl, (wx, wy, 0.005), (wx, wy, 0.072), 0.031, 0.037, segments=16, mat_idx=11)
    add_part_Limb(bm_tbl, (0.175, -0.125, 0.008), (0.265, -0.075, 0.014), 0.0055, 0.0045, segments=10, mat_idx=0)
    add_part_sphere(bm_tbl, (0.158, -0.135, 0.010), (0.021, 0.016, 0.008), segments=12, ring_count=8, mat_idx=10)

    # 5) Low-profile dark tackle tray with crimson latch on far-left rear corner (out of glass bottle silhouette!)
    add_part_box(bm_tbl, (-0.34, 0.28, 0.032), (0.20, 0.13, 0.064), rot_euler=(0, 0, 0.18), mat_idx=6)
    add_part_box(bm_tbl, (-0.33, 0.215, 0.042), (0.048, 0.010, 0.018), rot_euler=(0, 0, 0.18), mat_idx=9)
    finalize_mesh(
        "TableSupplies",
        bm_tbl,
        [m_table, m_bowl, m_glass, m_cap_b, m_label, m_cup, m_box, m_amber, m_pandan, m_gold_cap, m_saucer, m_water_in, m_grain],
    )

    # 2. Separate Morphable 3D Bait Dough Mass inside Bowl (BaitDoughMesh)
    bm_d = bmesh.new()
    add_part_sphere(bm_d, (0.0, 0.0, 0.046), (0.096, 0.088, 0.044), segments=18, ring_count=12, mat_idx=0)
    for lx, ly, lz, rx, ry, rz in (
        (-0.038, -0.022, 0.064, 0.052, 0.048, 0.030),
        (0.036, 0.018, 0.062, 0.050, 0.045, 0.028),
        (0.005, -0.032, 0.068, 0.046, 0.042, 0.026),
        (-0.018, 0.032, 0.060, 0.048, 0.044, 0.026),
    ):
        add_part_sphere(bm_d, (lx, ly, lz), (rx, ry, rz), segments=12, ring_count=8, mat_idx=0)
    finalize_mesh("BaitDoughMesh", bm_d, [m_dough])

    # 3. Separate Granular Pellet / Corn / Kroto Cluster Overlay (BaitGrainsMesh)
    bm_g = bmesh.new()
    for gi in range(22):
        ang = gi * 1.15
        rad = 0.018 + (gi % 5) * 0.015
        gx = math.cos(ang) * rad
        gy = math.sin(ang) * rad
        gz = 0.068 + (1.0 - rad / 0.09) * 0.018
        add_part_sphere(bm_g, (gx, gy, gz), (0.011, 0.009, 0.008), segments=8, ring_count=6, mat_idx=0)
    finalize_mesh("BaitGrainsMesh", bm_g, [m_grain])

    # 4. Close-Up Metallic Galatama Barbless Hook + Leader Line + Molded Hook-Bait + Articulated Hands!
    # Positioned slightly above & in front of bowl (0.0, -0.06, 0.20) for Scene 7 close-up camera!
    bm_hk = bmesh.new()
    hc = Vector((0.0, -0.06, 0.20))
    # Hook eye
    add_part_Limb(bm_hk, hc + Vector((0, 0, 0.054)), hc + Vector((0, 0, 0.060)), 0.0055, 0.0055, segments=10, mat_idx=0)
    # Straight shank
    add_part_Limb(bm_hk, hc + Vector((0, 0, 0.054)), hc + Vector((0, 0, -0.005)), 0.0024, 0.0022, segments=8, mat_idx=0)
    # Smooth J-bend segments leaving sharp barbless point exposed on +X side!
    bend_pts = [
        Vector((0.0, 0.0, -0.005)),
        Vector((0.006, 0.0, -0.022)),
        Vector((0.020, 0.0, -0.028)),
        Vector((0.034, 0.0, -0.018)),
        Vector((0.038, 0.0, 0.004)),
        Vector((0.035, 0.0, 0.020)), # Exposed sharp barbless point!
    ]
    for bi in range(len(bend_pts) - 1):
        r0 = 0.0022 if bi < 4 else 0.0018
        r1 = 0.0020 if bi < 4 else 0.0004
        add_part_Limb(bm_hk, hc + bend_pts[bi], hc + bend_pts[bi + 1], r0, r1, segments=8, mat_idx=0)
    # Monofilament leader rising from hook eye
    add_part_Limb(bm_hk, hc + Vector((0, 0, 0.058)), hc + Vector((-0.02, 0.01, 0.24)), 0.0011, 0.0011, segments=6, mat_idx=1)
    finalize_mesh("CloseUpHookMesh", bm_hk, [m_hook, m_line])

    # Neat Proportional Teardrop Hook-Bait wrapping lower shank while leaving hook eye (+0.058) & sharp barbless point (+0.035, 0, +0.020) CLEARLY EXPOSED!
    bm_hb = bmesh.new()
    add_part_sphere(bm_hb, hc + Vector((0.005, 0.0, 0.012)), (0.012, 0.011, 0.021), segments=18, ring_count=12, mat_idx=0)
    add_part_sphere(bm_hb, hc + Vector((0.012, 0.0, -0.008)), (0.013, 0.012, 0.014), segments=16, ring_count=10, mat_idx=0)
    finalize_mesh("CloseUpHookBaitMesh", bm_hb, [m_dough])

    # Realistic Asymmetric Close-Up Angler Hands with Smooth Separate Curved Fingernails (ZERO blocky remesh nail pixels!)
    # Left Hand (-X): holds upper hook eye & shank steadily; Right Hand (+X): pinches & molds dough teardrop onto shank!
    m_nail = make_mat("Mat_Nail", (0.58, 0.36, 0.27), roughness=0.28)
    for hname, sgn in (("PrepHandLeft", -1.0), ("PrepHandRight", 1.0)):
        bm_h = bmesh.new()
        z_shift = 0.032 if sgn < 0 else -0.004 # Left hand holds hook eye higher; right hand molds bait lower!
        forearm = hc + Vector((sgn * 0.24, -0.17, -0.050 + z_shift * 0.5))
        wrist = hc + Vector((sgn * 0.146, -0.094, -0.022 + z_shift * 0.7))
        palm = hc + Vector((sgn * 0.088, -0.040, -0.005 + z_shift))
        add_part_Limb(bm_h, forearm, wrist, 0.033, 0.028, segments=16, mat_idx=0)
        add_part_Limb(bm_h, wrist, palm, 0.028, 0.034, segments=16, mat_idx=0)
        add_part_sphere(bm_h, palm, (0.035, 0.039, 0.017), segments=18, ring_count=12, mat_idx=0)
        thenar = palm + Vector((-sgn * 0.016, 0.012, 0.009))
        add_part_sphere(bm_h, thenar, (0.018, 0.020, 0.013), segments=14, ring_count=10, mat_idx=0)

        # Opposing thumb pinching toward hook eye (Left) or dough teardrop (Right)
        pinch_target = (hc + Vector((-0.009, -0.008, 0.048))) if sgn < 0 else (hc + Vector((0.022, -0.010, 0.004)))
        th0 = thenar + Vector((-sgn * 0.015, 0.014, 0.004))
        th1 = palm.lerp(pinch_target, 0.56) + Vector((0.0, 0.014, 0.005))
        th2 = pinch_target
        add_part_Limb(bm_h, th0, th1, 0.0122, 0.0102, segments=12, mat_idx=0)
        add_part_Limb(bm_h, th1, th2, 0.0102, 0.0080, segments=12, mat_idx=0)
        add_part_sphere(bm_h, th1, (0.0105, 0.0105, 0.0100), segments=14, ring_count=10, mat_idx=0)
        add_part_sphere(bm_h, th2, (0.0082, 0.0090, 0.0074), segments=14, ring_count=10, mat_idx=0)

        nail_plates = [(th2 + Vector((sgn * 0.0038, -0.0032, 0.0035)), (0.0042, 0.0052, 0.0014))]
        # Index finger pinches opposite thumb; Middle, Ring, Pinky curl naturally downward out of sightline!
        finger_specs = [
            (0.020, 0.0094, 1.00, 0.002, False),
            (0.005, 0.0098, 0.98, -0.014, True),
            (-0.010, 0.0091, 0.90, -0.024, True),
            (-0.024, 0.0080, 0.78, -0.032, True),
        ]
        for dz, r_base, flen, curl_z, tucked in finger_specs:
            kn = palm + Vector((-sgn * 0.023, 0.029, dz))
            if not tucked:
                idx_target = (hc + Vector((-0.006, 0.010, 0.050))) if sgn < 0 else (hc + Vector((0.021, 0.011, 0.008)))
                p1 = kn.lerp(idx_target, 0.42) + Vector((0.0, 0.008, 0.004))
                p2 = kn.lerp(idx_target, 0.74) + Vector((0.0, 0.005, 0.002))
                tip_f = idx_target
            else:
                p1 = kn + Vector((-sgn * 0.018 * flen, 0.016 * flen, curl_z * 0.35))
                p2 = p1 + Vector((-sgn * 0.011 * flen, 0.004 * flen, curl_z * 0.65))
                tip_f = p2 + Vector((sgn * 0.004 * flen, -0.010 * flen, curl_z * 0.55))
            add_part_Limb(bm_h, kn, p1, r_base, r_base * 0.88, segments=12, mat_idx=0)
            add_part_Limb(bm_h, p1, p2, r_base * 0.87, r_base * 0.77, segments=12, mat_idx=0)
            add_part_Limb(bm_h, p2, tip_f, r_base * 0.76, r_base * 0.65, segments=12, mat_idx=0)
            for joint, rad in ((kn, r_base * 1.02), (p1, r_base * 0.89), (p2, r_base * 0.77), (tip_f, r_base * 0.66)):
                add_part_sphere(bm_h, joint, (rad, rad, rad * 0.92), segments=14, ring_count=10, mat_idx=0)
            if not tucked:
                nail_plates.append((tip_f + Vector((-sgn * 0.001, 0.0038, r_base * 0.46)), (0.0042, 0.0050, 0.0013)))

        hand = finalize_mesh(hname, bm_h, [m_skin, m_nail, m_cuff, m_cuff_red])
        # 1) Mobile-optimized smooth organic hand skin (5.8mm voxel + clean decimate -> reduces 16.8k tri bloat to ~4.8k!)
        bpy.context.view_layer.objects.active = hand
        remesh = hand.modifiers.new("SkinContinuity", "REMESH")
        remesh.mode = "VOXEL"
        remesh.voxel_size = 0.0058
        remesh.use_smooth_shade = True
        bpy.ops.object.modifier_apply(modifier=remesh.name)
        dec = hand.modifiers.new("MobileDecimate", "DECIMATE")
        dec.ratio = 0.28
        bpy.ops.object.modifier_apply(modifier=dec.name)

        # 2) Append smooth curved anatomical fingernail domes & tailored jersey sleeve cuff AFTER remesh (crisp clean borders!)
        bm_extra = bmesh.new()
        bm_extra.from_mesh(hand.data)
        for npos, nradii in nail_plates:
            add_part_sphere(bm_extra, npos, nradii, segments=12, ring_count=8, mat_idx=1)
        cuff_end = wrist.lerp(forearm, 0.16)
        cuff_outer = forearm + Vector((sgn * 0.03, -0.02, -0.01))
        add_part_Limb(bm_extra, cuff_outer, cuff_end, 0.037, 0.0315, segments=14, mat_idx=2)
        trim_a = wrist.lerp(forearm, 0.14)
        trim_b = wrist.lerp(forearm, 0.21)
        add_part_Limb(bm_extra, trim_b, trim_a, 0.0325, 0.0320, segments=14, mat_idx=3)
        ensure_box_uvs(bm_extra, "UVMap", scale=4.0)
        bm_extra.to_mesh(hand.data)
        bm_extra.free()

        # 3) Lightweight 3-bone articulated finger rig with UNIQUE L/R bone names (fixes duplicate HandPalm/HandThumb/HandIndex!)
        side_sfx = ".L" if sgn < 0 else ".R"
        palm_bn = "HandPalm" + side_sfx
        thumb_bn = "HandThumb" + side_sfx
        index_bn = "HandIndex" + side_sfx
        h_arm_data = bpy.data.armatures.new(hname + "Armature")
        h_arm_obj = bpy.data.objects.new(hname + "Rig", h_arm_data)
        bpy.context.collection.objects.link(h_arm_obj)
        bpy.context.view_layer.objects.active = h_arm_obj
        bpy.ops.object.mode_set(mode="EDIT")
        heb = h_arm_data.edit_bones
        b_palm = heb.new(palm_bn)
        b_palm.head = wrist
        b_palm.tail = palm
        b_thumb = heb.new(thumb_bn)
        b_thumb.head = th0
        b_thumb.tail = th2
        b_thumb.parent = b_palm
        idx_kn = palm + Vector((-sgn * 0.023, 0.029, 0.020))
        idx_tip = (hc + Vector((-0.006, 0.010, 0.050))) if sgn < 0 else (hc + Vector((0.021, 0.011, 0.008)))
        b_index = heb.new(index_bn)
        b_index.head = idx_kn
        b_index.tail = idx_tip
        b_index.parent = b_palm
        bpy.ops.object.mode_set(mode="OBJECT")

        vg_palm = hand.vertex_groups.new(name=palm_bn)
        vg_thumb = hand.vertex_groups.new(name=thumb_bn)
        vg_index = hand.vertex_groups.new(name=index_bn)
        for v in hand.data.vertices:
            co = v.co
            d_th = (co - th2).length
            d_ix = (co - idx_tip).length
            if d_th < 0.042 and d_th <= d_ix:
                w = max(0.25, 1.0 - d_th / 0.045)
                vg_thumb.add([v.index], w, "REPLACE")
                if w < 1.0:
                    vg_palm.add([v.index], 1.0 - w, "REPLACE")
            elif d_ix < 0.044:
                w = max(0.25, 1.0 - d_ix / 0.048)
                vg_index.add([v.index], w, "REPLACE")
                if w < 1.0:
                    vg_palm.add([v.index], 1.0 - w, "REPLACE")
            else:
                vg_palm.add([v.index], 1.0, "REPLACE")
        hand.parent = h_arm_obj
        hmod = hand.modifiers.new(name="Armature", type="ARMATURE")
        hmod.object = h_arm_obj

    # Ensure every static mesh in bait_prep_station.glb also has UVs
    for obj in bpy.data.objects:
        if obj.type == "MESH" and not obj.data.uv_layers:
            bm_u = bmesh.new()
            bm_u.from_mesh(obj.data)
            ensure_box_uvs(bm_u, "UVMap", scale=2.0)
            bm_u.to_mesh(obj.data)
            bm_u.free()

    save_blend("tackle/bait_prep_station.blend")
    export_glb("bait_prep_station.glb", animations=False)

    # 7B. Lush Broadleaf Indonesian Shade Tree (Trembesi / Mangga Kolam) matching reference skyline!
    reset_scene()
    m_bark = make_mat("Mat_ShadeBark", (0.34, 0.26, 0.19), roughness=0.92)
    m_can1 = make_mat("Mat_CanopyDeep", (0.15, 0.36, 0.14), roughness=0.78)
    m_can2 = make_mat("Mat_CanopySunlit", (0.24, 0.48, 0.17), roughness=0.72)
    bm_tr = bmesh.new()
    add_part_Limb(bm_tr, (0, 0, 0.0), (0.05, -0.04, 2.4), 0.34, 0.24, segments=10, mat_idx=0)
    for bx, by, bz in ((-1.1, 0.4, 3.9), (1.1, -0.3, 4.0), (0.1, 1.0, 4.2), (-0.2, -0.9, 3.8)):
        add_part_Limb(bm_tr, (0.05, -0.04, 2.2), (bx, by, bz), 0.16, 0.08, segments=8, mat_idx=0)
    canopy_blobs = [
        ((0.0, 0.0, 4.8), (2.4, 2.2, 1.45), 2),
        ((-1.4, 0.5, 4.2), (1.65, 1.55, 1.15), 1),
        ((1.4, -0.4, 4.3), (1.70, 1.50, 1.20), 2),
        ((0.2, 1.3, 4.4), (1.60, 1.45, 1.10), 1),
        ((-0.3, -1.2, 4.1), (1.55, 1.40, 1.05), 2),
    ]
    for cpos, crad, cmat in canopy_blobs:
        add_part_sphere(bm_tr, cpos, crad, segments=12, ring_count=8, mat_idx=cmat)
    finalize_mesh("TropicalShadeTree", bm_tr, [m_bark, m_can1, m_can2])
    export_glb("tropical_shade_tree.glb")

    # 7C. Indonesian Red-and-White Flagpole (Bendera Merah Putih) with subdivided FlagCloth for real-time wind waving!
    reset_scene()
    m_fpole = make_mat("Mat_FlagPoleWhite", (0.90, 0.92, 0.94), roughness=0.35, metallic=0.45)
    m_fred = make_mat("Mat_FlagMerah", (0.84, 0.10, 0.10), roughness=0.62)
    m_fwht = make_mat("Mat_FlagPutih", (0.96, 0.96, 0.96), roughness=0.62)
    bm_p = bmesh.new()
    add_part_Limb(bm_p, (0, 0, 0.0), (0, 0, 6.45), 0.045, 0.028, segments=10, mat_idx=0)
    add_part_sphere(bm_p, (0, 0, 6.48), (0.055, 0.055, 0.055), segments=10, ring_count=8, mat_idx=0)
    finalize_mesh("FlagPole", bm_p, [m_fpole])

    bm_c = bmesh.new()
    seg_x = 12
    seg_z = 4
    span_x = 1.56
    z_bot = 5.62
    z_top = 6.26
    grid = []
    for iz in range(seg_z + 1):
        row = []
        vz = z_bot + (z_top - z_bot) * (iz / float(seg_z))
        for ix in range(seg_x + 1):
            vx = 0.03 + span_x * (ix / float(seg_x))
            row.append(bm_c.verts.new((vx, 0.0, vz)))
        grid.append(row)
    for iz in range(seg_z):
        mat_i = 1 if iz >= seg_z // 2 else 2  # Top half Merah (1), bottom half Putih (2)
        for ix in range(seg_x):
            f = bm_c.faces.new((grid[iz][ix], grid[iz][ix + 1], grid[iz + 1][ix + 1], grid[iz + 1][ix]))
            f.smooth = True
            f.material_index = mat_i
    finalize_mesh("FlagCloth", bm_c, [m_fpole, m_fred, m_fwht])
    export_glb("bendera_merah_putih.glb")

    # 7D. Sculpted Indonesian Automatic Scooter (Motor Matic Parkir Pemancing) — replaces primitive box placeholder!
    reset_scene()
    m_mbody = make_mat("Mat_ScooterBody", (0.76, 0.13, 0.14), roughness=0.28, metallic=0.18)
    m_mtrim = make_mat("Mat_ScooterDarkPlastic", (0.11, 0.12, 0.14), roughness=0.68)
    m_mseat = make_mat("Mat_ScooterSeatVinyl", (0.08, 0.08, 0.09), roughness=0.56)
    m_mtire = make_mat("Mat_ScooterTire", (0.07, 0.07, 0.08), roughness=0.88)
    m_mrim = make_mat("Mat_ScooterAlloy", (0.76, 0.79, 0.82), roughness=0.26, metallic=0.88)
    m_mlamp = make_mat("Mat_ScooterHeadlamp", (0.94, 0.96, 1.0), roughness=0.12, emission=(0.90, 0.95, 1.0, 0.35))
    bm_sc = bmesh.new()
    # Front & Rear tires + alloy hubs (aligned along Y forward/back, X axle)
    for wy in (-0.62, 0.58):
        add_part_Limb(bm_sc, (-0.055, wy, 0.24), (0.055, wy, 0.24), 0.23, 0.23, segments=14, mat_idx=3)
        add_part_Limb(bm_sc, (-0.062, wy, 0.24), (0.062, wy, 0.24), 0.135, 0.135, segments=12, mat_idx=4)
    # Front fork legs & aerodynamic front shield fairing
    for fx in (-0.07, 0.07):
        add_part_Limb(bm_sc, (fx, -0.62, 0.24), (fx * 0.85, -0.44, 0.76), 0.022, 0.024, segments=8, mat_idx=4)
    add_part_sphere(bm_sc, (0.0, -0.50, 0.62), (0.19, 0.16, 0.26), segments=12, ring_count=8, mat_idx=0)
    add_part_box(bm_sc, (0.0, -0.64, 0.44), (0.24, 0.22, 0.06), rot_euler=(0.32, 0, 0), mat_idx=0)
    # Headlamp cowling + LED lens + handlebars + dual rear-view mirrors
    add_part_sphere(bm_sc, (0.0, -0.45, 0.93), (0.15, 0.13, 0.10), segments=10, ring_count=8, mat_idx=0)
    add_part_sphere(bm_sc, (0.0, -0.56, 0.92), (0.09, 0.04, 0.055), segments=10, ring_count=6, mat_idx=5)
    add_part_Limb(bm_sc, (-0.31, -0.41, 0.96), (0.31, -0.41, 0.96), 0.018, 0.018, segments=8, mat_idx=1)
    for sx in (-1.0, 1.0):
        add_part_Limb(bm_sc, (sx * 0.22, -0.42, 0.97), (sx * 0.29, -0.40, 1.12), 0.007, 0.006, segments=6, mat_idx=4)
        add_part_sphere(bm_sc, (sx * 0.31, -0.40, 1.13), (0.052, 0.022, 0.036), segments=8, ring_count=6, mat_idx=1)
    # Step-through floorboard (dek kaki matic), rear body panels, stepped dual seat & exhaust muffler
    add_part_box(bm_sc, (0.0, -0.12, 0.24), (0.34, 0.48, 0.07), mat_idx=1)
    add_part_sphere(bm_sc, (0.0, 0.34, 0.56), (0.21, 0.44, 0.19), segments=12, ring_count=8, mat_idx=0)
    add_part_sphere(bm_sc, (0.0, 0.28, 0.73), (0.17, 0.38, 0.085), segments=12, ring_count=8, mat_idx=2)
    add_part_Limb(bm_sc, (0.14, 0.18, 0.23), (0.16, 0.66, 0.31), 0.042, 0.048, segments=10, mat_idx=1)
    add_part_box(bm_sc, (0.0, 0.72, 0.68), (0.24, 0.14, 0.04), mat_idx=4)
    finalize_mesh("MotorMaticParkir", bm_sc, [m_mbody, m_mtrim, m_mseat, m_mtire, m_mrim, m_mlamp])
    export_glb("motor_matic_parkir.glb")


if __name__ == "__main__":
    only = None
    if "--only" in sys.argv:
        idx = sys.argv.index("--only")
        if idx + 1 < len(sys.argv):
            only = set(sys.argv[idx + 1].split(","))
    builders = [
        ("angler", build_angler_humanoid),
        ("rod", build_fishing_rod_spinning),
        ("bobber", build_bobber_and_hand_net),
        ("lapak", build_lapak_and_umbrella),
        ("venue", build_indonesian_venue_props),
        ("fish", build_galatama_fish_models),
        ("bait", build_bait_prep_and_venue_extras),
    ]
    for key, fn in builders:
        if only is None or key in only:
            fn()
    print("=== GALATAMA 3D GLB ASSET GENERATION COMPLETE ===")
