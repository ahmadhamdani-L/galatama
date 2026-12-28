#!/usr/bin/env python3
"""
Generates 8 UV-aligned facial expression textures (Male & Female x Neutral/Happy/Focus/Shocked)
from client/assets/textures/angler_face_albedo.png using smooth localized grid mesh warps
and natural shading adjustments in pure PIL (zero external numpy dependency!).
"""
import math
import os
from PIL import Image, ImageFilter, ImageEnhance

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC_FACE = os.path.join(ROOT, "client/assets/textures/angler_face_albedo.png")
OUT_DIR = os.path.join(ROOT, "client/assets/textures/faces")
os.makedirs(OUT_DIR, exist_ok=True)


def gauss2d(nx, ny, cx, cy, sx, sy):
    return math.exp(-0.5 * (((nx - cx) / sx) ** 2 + ((ny - cy) / sy) ** 2))


def mesh_warp(img, disp_fn, grid=32):
    """Smooth bilinear grid warp via PIL Image.MESH (native C speed!)."""
    W, H = img.size
    step_x = W / grid
    step_y = H / grid
    mesh = []
    for gy in range(grid):
        for gx in range(grid):
            x0, y0 = int(round(gx * step_x)), int(round(gy * step_y))
            x1, y1 = int(round((gx + 1) * step_x)), int(round((gy + 1) * step_y))
            corners = [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]
            src_quad = []
            for cx, cy in corners:
                dx, dy = disp_fn(cx / W, cy / H)
                sx = max(0.0, min(W - 1.0, cx - dx * W))
                sy = max(0.0, min(H - 1.0, cy - dy * H))
                src_quad.extend([sx, sy])
            mesh.append(((x0, y0, x1, y1), tuple(src_quad)))
    return img.transform((W, H), Image.MESH, mesh, resample=Image.BICUBIC)


def blend_regions(img, tint_fn):
    W, H = img.size
    out = img.copy()
    blur = img.filter(ImageFilter.GaussianBlur(4))
    px = out.load()
    bp = blur.load()
    for y in range(H):
        ny = y / H
        for x in range(W):
            nx = x / W
            r, g, b = px[x, y]
            br, bg, bb = bp[x, y]
            nr, ng, nb = tint_fn(nx, ny, r, g, b, br, bg, bb)
            px[x, y] = (max(0, min(255, int(nr))), max(0, min(255, int(ng))), max(0, min(255, int(nb))))
    return out


def make_female_base(src_rgb):
    def disp(nx, ny):
        jaw_l = gauss2d(nx, ny, 0.23, 0.78, 0.10, 0.14)
        jaw_r = gauss2d(nx, ny, 0.77, 0.78, 0.10, 0.14)
        nose_l = gauss2d(nx, ny, 0.43, 0.56, 0.045, 0.06)
        nose_r = gauss2d(nx, ny, 0.57, 0.56, 0.045, 0.06)
        brow_l = gauss2d(nx, ny, 0.30, 0.30, 0.08, 0.035)
        brow_r = gauss2d(nx, ny, 0.70, 0.30, 0.08, 0.035)
        lip_u = gauss2d(nx, ny, 0.50, 0.735, 0.095, 0.022)
        lip_d = gauss2d(nx, ny, 0.50, 0.790, 0.090, 0.024)
        dx = (jaw_l - jaw_r) * 0.022 + (nose_l - nose_r) * 0.011
        dy = -(brow_l + brow_r) * 0.014 - lip_u * 0.008 + lip_d * 0.008
        return dx, dy

    warped = mesh_warp(src_rgb, disp, grid=36)

    def tint(nx, ny, r, g, b, br, bg, bb):
        # Smooth upper-lip / chin shadow softly & brighten complexion
        stub = min(1.0, gauss2d(nx, ny, 0.50, 0.71, 0.13, 0.045) + gauss2d(nx, ny, 0.50, 0.87, 0.16, 0.08))
        if stub > 0.01:
            k = stub * 0.50
            r = r * (1 - k) + (br + 12) * k
            g = g * (1 - k) + (bg + 9) * k
            b = b * (1 - k) + (bb + 6) * k
        # Soft rose lip tint
        lip = gauss2d(nx, ny, 0.50, 0.765, 0.105, 0.030)
        if lip > 0.02:
            k = lip * 0.28
            r = r * (1 - k) + 216 * k
            g = g * (1 - k) + 114 * k
            b = b * (1 - k) + 112 * k
        # Warm rosy cheekbones
        chk = gauss2d(nx, ny, 0.28, 0.57, 0.09, 0.065) + gauss2d(nx, ny, 0.72, 0.57, 0.09, 0.065)
        if chk > 0.02:
            k = min(1.0, chk) * 0.13
            r = r * (1 - k) + 224 * k
            g = g * (1 - k) + 144 * k
            b = b * (1 - k) + 126 * k
        # Subtle defined upper lash line
        lash = gauss2d(nx, ny, 0.325, 0.378, 0.075, 0.011) + gauss2d(nx, ny, 0.675, 0.378, 0.075, 0.011)
        if lash > 0.02:
            k = min(1.0, lash) * 0.34
            r = r * (1 - k) + 24 * k
            g = g * (1 - k) + 16 * k
            b = b * (1 - k) + 14 * k
        return r, g, b

    out = blend_regions(warped, tint)
    return ImageEnhance.Brightness(out).enhance(1.05)


def apply_expression(base_pil, expr):
    if expr == "neutral":
        return base_pil.copy()

    if expr == "happy":
        def disp(nx, ny):
            mc_l = gauss2d(nx, ny, 0.37, 0.765, 0.070, 0.052)
            mc_r = gauss2d(nx, ny, 0.63, 0.765, 0.070, 0.052)
            ch_l = gauss2d(nx, ny, 0.31, 0.50, 0.095, 0.065)
            ch_r = gauss2d(nx, ny, 0.69, 0.50, 0.095, 0.065)
            br = gauss2d(nx, ny, 0.32, 0.30, 0.09, 0.035) + gauss2d(nx, ny, 0.68, 0.30, 0.09, 0.035)
            dx = -mc_l * 0.020 + mc_r * 0.020
            dy = -(mc_l + mc_r) * 0.044 - (ch_l + ch_r) * 0.020 - br * 0.012
            return dx, dy
        w = mesh_warp(base_pil, disp, grid=36)
        def tint(nx, ny, r, g, b, _br, _bg, _bb):
            t = gauss2d(nx, ny, 0.50, 0.758, 0.072, 0.009)
            if t > 0.05:
                k = t * 0.68
                r = r * (1 - k) + 244 * k
                g = g * (1 - k) + 238 * k
                b = b * (1 - k) + 226 * k
            return r, g, b
        return blend_regions(w, tint)

    if expr == "focus":
        def disp(nx, ny):
            ib_l = gauss2d(nx, ny, 0.42, 0.31, 0.075, 0.040)
            ib_r = gauss2d(nx, ny, 0.58, 0.31, 0.075, 0.040)
            le_l = gauss2d(nx, ny, 0.33, 0.44, 0.070, 0.026)
            le_r = gauss2d(nx, ny, 0.67, 0.44, 0.070, 0.026)
            mu = gauss2d(nx, ny, 0.50, 0.745, 0.095, 0.024)
            md = gauss2d(nx, ny, 0.50, 0.785, 0.095, 0.024)
            dx = (ib_l - ib_r) * 0.018
            dy = (ib_l + ib_r) * 0.028 - (le_l + le_r) * 0.016 + mu * 0.011 - md * 0.011
            return dx, dy
        w = mesh_warp(base_pil, disp, grid=36)
        def tint(nx, ny, r, g, b, _br, _bg, _bb):
            f = gauss2d(nx, ny, 0.50, 0.32, 0.032, 0.028)
            if f > 0.05:
                k = f * 0.24
                r = r * (1 - k) + 74 * k
                g = g * (1 - k) + 46 * k
                b = b * (1 - k) + 32 * k
            return r, g, b
        return blend_regions(w, tint)

    if expr == "shocked":
        def disp(nx, ny):
            br = gauss2d(nx, ny, 0.33, 0.30, 0.095, 0.042) + gauss2d(nx, ny, 0.67, 0.30, 0.095, 0.042)
            ue = gauss2d(nx, ny, 0.33, 0.37, 0.070, 0.026) + gauss2d(nx, ny, 0.67, 0.37, 0.070, 0.026)
            le = gauss2d(nx, ny, 0.33, 0.43, 0.070, 0.026) + gauss2d(nx, ny, 0.67, 0.43, 0.070, 0.026)
            llip = gauss2d(nx, ny, 0.50, 0.79, 0.088, 0.046)
            ulip = gauss2d(nx, ny, 0.50, 0.74, 0.080, 0.025)
            mc_l = gauss2d(nx, ny, 0.38, 0.77, 0.055, 0.042)
            mc_r = gauss2d(nx, ny, 0.62, 0.77, 0.055, 0.042)
            dx = (mc_l - mc_r) * 0.018
            dy = -br * 0.038 - ue * 0.014 + le * 0.012 + llip * 0.048 - ulip * 0.012
            return dx, dy
        w = mesh_warp(base_pil, disp, grid=36)
        def tint(nx, ny, r, g, b, _br, _bg, _bb):
            cav = gauss2d(nx, ny, 0.50, 0.780, 0.052, 0.026)
            if cav > 0.05:
                k = cav * 0.85
                r = r * (1 - k) + 42 * k
                g = g * (1 - k) + 18 * k
                b = b * (1 - k) + 18 * k
            return r, g, b
        return blend_regions(w, tint)

    return base_pil.copy()


def main():
    male_base = Image.open(SRC_FACE).convert("RGB").resize((512, 512), Image.LANCZOS)
    female_base = make_female_base(male_base)
    for gender, base in (("male", male_base), ("female", female_base)):
        for expr in ("neutral", "happy", "focus", "shocked"):
            img = apply_expression(base, expr)
            out_path = os.path.join(OUT_DIR, f"face_{gender}_{expr}.png")
            img.save(out_path, "PNG")
    print("FACE_EXPRESSIONS_8_OK")


if __name__ == "__main__":
    main()
