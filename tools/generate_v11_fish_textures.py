#!/usr/bin/env python3
"""
Generates high-craft organic UV side-profile albedo textures (512x512) for the 3 V1.1 Galatama species:
  - fish_gurame_albedo.png (Gurame Soang)
  - fish_nila_albedo.png (Nila Merah Bangkok)
  - fish_arapaima_albedo.png (Arapaima Gigas)
Note: 2D FishDex icons (fish_gurame.png, fish_nila.png, fish_arapaima.png) are rendered directly
from our 3D rigged GLB models in Godot Metal with 3-point studio lighting so they look photorealistic!
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TEX_DIR = os.path.join(ROOT, "client/assets/textures")
os.makedirs(TEX_DIR, exist_ok=True)


def clamp(v):
    return max(0, min(255, int(v)))


def lerp_rgb(c0, c1, t):
    t = max(0.0, min(1.0, t))
    return (c0[0] + (c1[0] - c0[0]) * t, c0[1] + (c1[1] - c0[1]) * t, c0[2] + (c1[2] - c0[2]) * t)


def fbm(x, y):
    return (
        0.52 * math.sin(x * 1.7 + math.cos(y * 1.9)) * math.cos(y * 1.5 - x * 0.8)
        + 0.30 * math.sin(x * 3.9 - y * 2.7)
        + 0.18 * math.cos(x * 7.3 + y * 6.1)
    )


def make_fish_albedo(species):
    W, H = 512, 512
    img = Image.new("RGB", (W, H))
    px = img.load()

    for y in range(H):
        v = y / (H - 1)
        for x in range(W):
            u = x / (W - 1)
            n = fbm(u * 6.0, v * 5.0)

            # Organic crescent overlapping scale pattern (subtle, natural, never dot-grid!)
            if species == "arapaima":
                sx, sy = 24.0, 14.0
            elif species == "gurame":
                sx, sy = 36.0, 24.0
            else:
                sx, sy = 42.0, 26.0

            row = math.floor(v * sy)
            fx = (u * sx + (0.5 if int(row) % 2 else 0.0)) % 1.0
            fy = (v * sy) % 1.0
            # Crescent edge on trailing (+u) side of each scale
            cres = math.hypot((fx - 0.30) * 1.15, (fy - 0.50) * 1.30)
            edge_band = math.exp(-((cres - 0.54) / 0.11) ** 2)
            body_mask = max(0.0, min(1.0, (u - 0.18) / 0.10)) * max(0.0, min(1.0, (0.85 - u) / 0.10))
            fin_ray = 0.5 + 0.5 * math.sin(v * 110.0 + u * 22.0)

            if species == "gurame":
                c_top = (36, 44, 34)
                c_mid = (104, 98, 74)
                c_bot = (182, 174, 146)
                base = lerp_rgb(c_top, c_mid, v / 0.54) if v < 0.54 else lerp_rgb(c_mid, c_bot, (v - 0.54) / 0.46)
                # Subtle golden-bronze lateral shimmer & soft vertical bars
                bar = max(0.0, math.sin(u * 24.0 + n * 0.4))
                if 0.24 < u < 0.78 and 0.16 < v < 0.72:
                    base = lerp_rgb(base, (52, 50, 38), bar * 0.16)
                # Organic scale micro-contrast
                r = base[0] * (1.0 - edge_band * 0.22 * body_mask) + n * 8
                g = base[1] * (1.0 - edge_band * 0.22 * body_mask) + n * 7
                b = base[2] * (1.0 - edge_band * 0.20 * body_mask) + n * 5
                if u > 0.78:
                    t_fin = min(1.0, (u - 0.78) / 0.14)
                    r, g, b = lerp_rgb((r, g, b), (58 + fin_ray * 22, 54 + fin_ray * 20, 42 + fin_ray * 14), t_fin * 0.65)

            elif species == "nila":
                c_top = (182, 46, 28)
                c_mid = (232, 98, 58)
                c_bot = (242, 214, 198)
                base = lerp_rgb(c_top, c_mid, v / 0.52) if v < 0.52 else lerp_rgb(c_mid, c_bot, (v - 0.52) / 0.48)
                if n > 0.28 and v < 0.58 and 0.14 < u < 0.82:
                    base = lerp_rgb(base, (132, 28, 20), (n - 0.28) * 0.48)
                r = base[0] * (1.0 - edge_band * 0.16 * body_mask) + n * 9
                g = base[1] * (1.0 - edge_band * 0.18 * body_mask) + n * 7
                b = base[2] * (1.0 - edge_band * 0.16 * body_mask) + n * 6
                if u > 0.78:
                    t_fin = min(1.0, (u - 0.78) / 0.14)
                    r, g, b = lerp_rgb((r, g, b), (206 + fin_ray * 24, 68 + fin_ray * 20, 46 + fin_ray * 14), t_fin * 0.58)

            else:  # arapaima
                c_top = (36, 48, 30)
                c_mid = (76, 88, 62)
                c_bot = (162, 162, 144)
                base = lerp_rgb(c_top, c_mid, v / 0.52) if v < 0.52 else lerp_rgb(c_mid, c_bot, (v - 0.52) / 0.48)
                # Iconic fiery crimson crescent edges on posterior armored scales!
                red_zone = max(0.0, min(1.0, (u - 0.36) / 0.42)) * max(0.0, min(1.0, (0.90 - abs(v - 0.50) * 1.45)))
                crimson = edge_band * red_zone * body_mask
                base = lerp_rgb(base, (216, 36, 26), crimson * 0.92)
                r = base[0] * (1.0 - edge_band * 0.24 * body_mask * (1.0 - red_zone)) + n * 7
                g = base[1] * (1.0 - edge_band * 0.26 * body_mask) + n * 6
                b = base[2] * (1.0 - edge_band * 0.24 * body_mask) + n * 5
                if u > 0.80:
                    t_fin = min(1.0, (u - 0.80) / 0.12)
                    r, g, b = lerp_rgb((r, g, b), (168 + fin_ray * 28, 34 + fin_ray * 14, 26 + fin_ray * 10), t_fin * 0.72)

            # Soft natural curved gill operculum shadow
            gill_u = 0.215 + 0.022 * math.sin((v - 0.5) * 3.8)
            gd = abs(u - gill_u)
            if 0.24 < v < 0.74 and gd < 0.014:
                k = math.exp(-((gd / 0.006) ** 2)) * 0.42
                r *= (1.0 - k)
                g *= (1.0 - k)
                b *= (1.0 - k)

            px[x, y] = (clamp(r), clamp(g), clamp(b))

    img = img.filter(ImageFilter.SMOOTH)
    d = ImageDraw.Draw(img)
    eye_cfg = {
        "gurame":   (int(W * 0.115), int(H * 0.415), 16, (196, 152, 58)),
        "nila":     (int(W * 0.112), int(H * 0.410), 17, (226, 166, 52)),
        "arapaima": (int(W * 0.088), int(H * 0.395), 12, (190, 142, 46)),
    }[species]
    ex, ey, er, iris_c = eye_cfg
    d.ellipse((ex - er - 2, ey - er - 2, ex + er + 2, ey + er + 2), fill=(24, 20, 16))
    d.ellipse((ex - er, ey - er, ex + er, ey + er), fill=iris_c)
    d.ellipse((ex - int(er * 0.62), ey - int(er * 0.62), ex + int(er * 0.62), ey + int(er * 0.62)), fill=(10, 12, 14))
    d.ellipse((ex - int(er * 0.36), ey - int(er * 0.42), ex - int(er * 0.08), ey - int(er * 0.14)), fill=(250, 252, 255))

    out_path = os.path.join(TEX_DIR, f"fish_{species}_albedo.png")
    img.save(out_path, "PNG")


if __name__ == "__main__":
    for sp in ("gurame", "nila", "arapaima"):
        make_fish_albedo(sp)
    print("V11_FISH_ORGANIC_ALBEDOS_OK")
