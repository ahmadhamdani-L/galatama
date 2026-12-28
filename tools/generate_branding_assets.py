#!/usr/bin/env python3
"""
Generates official commercial-grade branding assets for GALATAMA INDONESIA ONLINE:
  1. client/assets/branding/galatama_app_icon.png (512x512) + art_source master (1024x1024)
  2. client/assets/branding/galatama_logo_emblem.png (900x360 transparent PNG)
  3. client/assets/branding/galatama_boot_splash.png (1280x720 zero-Godot boot splash key art)
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance, ImageChops

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LELE_KEYART = os.path.join(ROOT, "client/assets/lele.png")
OUT_BRAND = os.path.join(ROOT, "client/assets/branding")
OUT_MASTER = os.path.join(ROOT, "art_source/branding")
os.makedirs(OUT_BRAND, exist_ok=True)
os.makedirs(OUT_MASTER, exist_ok=True)


def load_font(candidates, size):
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


FONT_HERO = [
    "/System/Library/Fonts/Supplemental/Impact.ttf",
    "/System/Library/Fonts/Supplemental/Arial Black.ttf",
    "/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf",
]
FONT_SUB = [
    "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf",
    "/System/Library/Fonts/Supplemental/Futura.ttc",
    "/System/Library/Fonts/Supplemental/Trebuchet MS Bold.ttf",
]


def make_metallic_gold_text(text, font, stroke_w=8, pad=28, tracking=4):
    """Renders crisp sculpted 3D beveled metallic gold display text on transparent RGBA."""
    dummy = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
    dd = ImageDraw.Draw(dummy)
    # Measure with custom tracking
    widths = []
    max_h = 0
    for ch in text:
        bb = dd.textbbox((0, 0), ch, font=font)
        widths.append(max(bb[2] - bb[0], int(font.size * 0.25)))
        max_h = max(max_h, bb[3] - bb[1])
    total_w = sum(widths) + tracking * max(0, len(text) - 1)
    W = total_w + pad * 2
    H = max_h + pad * 2 + 24

    def draw_tracked(draw_obj, xy, fill, stroke=0, stroke_fill=None):
        x, y = xy
        for idx, ch in enumerate(text):
            draw_obj.text((x, y), ch, font=font, fill=fill, stroke_width=stroke, stroke_fill=stroke_fill)
            x += widths[idx] + tracking

    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # 1. Soft dark drop shadow
    shad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shad)
    draw_tracked(sd, (pad + 4, pad + 11), (4, 10, 18, 220), stroke=stroke_w + 4, stroke_fill=(4, 10, 18, 220))
    shad = shad.filter(ImageFilter.GaussianBlur(7))
    canvas = Image.alpha_composite(canvas, shad)

    # 2. 3D Extruded dark bronze/navy rim
    ext = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ed = ImageDraw.Draw(ext)
    for step in range(6, 0, -1):
        col = (28, 22, 12, 255) if step > 3 else (72, 48, 14, 255)
        draw_tracked(ed, (pad, pad + step), col, stroke=stroke_w + 1, stroke_fill=(14, 24, 34, 255))
    canvas = Image.alpha_composite(canvas, ext)

    # 3. Crisp dark navy contour stroke
    outline = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(outline)
    draw_tracked(od, (pad, pad), (12, 24, 36, 255), stroke=stroke_w, stroke_fill=(12, 24, 36, 255))
    canvas = Image.alpha_composite(canvas, outline)

    # 4. Sculpted metallic gold gradient fill (champagne highlight -> rich gold -> warm amber -> bright edge)
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    draw_tracked(md, (pad, pad), 255)

    grad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gp = grad.load()
    y0, y1 = pad, pad + max_h
    for y in range(H):
        t = max(0.0, min(1.0, (y - y0) / max(1, (y1 - y0))))
        if t < 0.28:
            u = t / 0.28
            r = int(255 * (1 - u) + 255 * u)
            g = int(248 * (1 - u) + 224 * u)
            b = int(204 * (1 - u) + 112 * u)
        elif t < 0.54:
            u = (t - 0.28) / 0.26
            r = int(255 * (1 - u) + 228 * u)
            g = int(224 * (1 - u) + 162 * u)
            b = int(112 * (1 - u) + 34 * u)
        elif t < 0.78:
            u = (t - 0.54) / 0.24
            r = int(228 * (1 - u) + 178 * u)
            g = int(162 * (1 - u) + 112 * u)
            b = int(34 * (1 - u) + 18 * u)
        else:
            u = (t - 0.78) / 0.22
            r = int(178 * (1 - u) + 245 * u)
            g = int(112 * (1 - u) + 196 * u)
            b = int(18 * (1 - u) + 76 * u)
        for x in range(W):
            # Subtle diagonal metallic sheen band
            diag = (x * 0.42 + y * 0.9) / max(1, W)
            shine = max(0.0, 1.0 - abs(diag - 0.48) * 9.0) * 46.0
            gp[x, y] = (min(255, int(r + shine)), min(255, int(g + shine * 0.92)), min(255, int(b + shine * 0.6)), 255)

    fill_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fill_layer.paste(grad, (0, 0), mask)
    canvas = Image.alpha_composite(canvas, fill_layer)

    # 5. Crisp inner top specular rim
    rim_mask = ImageChops.subtract(mask, ImageChops.offset(mask, 0, 3))
    rim_layer = Image.new("RGBA", (W, H), (255, 252, 224, 155))
    rim_out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rim_out.paste(rim_layer, (0, 0), rim_mask)
    canvas = Image.alpha_composite(canvas, rim_out)

    bbox = canvas.getbbox()
    return canvas.crop(bbox) if bbox else canvas


def draw_gold_crest_icon(size=180):
    """Draws an ornate golden tournament fishing crest (curving rod + gold hook + crown + Merah-Putih ribbon)."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = size // 2, size // 2 + 8

    # Soft golden halo behind crest
    halo = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hd.ellipse((cx - 64, cy - 64, cx + 64, cy + 64), fill=(255, 204, 72, 70))
    halo = halo.filter(ImageFilter.GaussianBlur(14))
    img = Image.alpha_composite(img, halo)
    d = ImageDraw.Draw(img)

    # Shield / medallion dark emerald-navy core with double metallic gold border
    r_out = 56
    d.ellipse((cx - r_out, cy - r_out, cx + r_out, cy + r_out), fill=(11, 29, 40, 245), outline=(244, 198, 76, 255), width=5)
    d.ellipse((cx - r_out + 7, cy - r_out + 7, cx + r_out - 7, cy + r_out - 7), outline=(182, 134, 34, 210), width=2)

    # Stylized golden fishing hook inside medallion
    hook_pts = []
    for deg in range(-15, 210, 6):
        rad = math.radians(deg)
        hx = cx + int(22 * math.cos(rad))
        hy = cy + 6 + int(24 * math.sin(rad))
        hook_pts.append((hx, hy))
    d.line([(cx + 22, cy - 34), (cx + 22, cy + 8)], fill=(255, 232, 138, 255), width=6)
    d.line(hook_pts, fill=(248, 200, 74, 255), width=6, joint="curve")
    # Hook eye ring
    d.ellipse((cx + 15, cy - 42, cx + 29, cy - 28), outline=(255, 236, 152, 255), width=4)
    # Hook barb tip
    d.polygon([(cx - 24, cy + 1), (cx - 12, cy - 11), (cx - 10, cy + 5)], fill=(255, 238, 160, 255))

    # Dynamic stylized water wave arc
    wave_pts = [(cx - 38, cy + 16), (cx - 20, cy + 28), (cx, cy + 20), (cx + 20, cy + 30), (cx + 38, cy + 16)]
    d.line(wave_pts, fill=(56, 224, 206, 235), width=4, joint="curve")

    # Small Indonesian Merah-Putih championship crest bar at top of medallion
    d.rounded_rectangle((cx - 26, cy - 66, cx + 26, cy - 58), radius=2, fill=(235, 38, 42, 255))
    d.rounded_rectangle((cx - 26, cy - 58, cx + 26, cy - 51), radius=2, fill=(248, 250, 252, 255))
    d.rounded_rectangle((cx - 27, cy - 67, cx + 27, cy - 50), radius=3, outline=(244, 198, 76, 255), width=2)

    return img


def build_logo_emblem():
    """Creates standalone transparent 900x360 official game logo emblem."""
    W, H = 900, 360
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # Top golden tournament crest
    crest = draw_gold_crest_icon(144)
    canvas.alpha_composite(crest, ((W - crest.width) // 2, 2))

    # Hero metallic gold "GALATAMA" title
    f_hero = load_font(FONT_HERO, 128)
    title_img = make_metallic_gold_text("GALATAMA", f_hero, stroke_w=8, pad=26, tracking=6)
    if title_img.width > 820:
        scale = 820.0 / title_img.width
        title_img = title_img.resize((int(title_img.width * scale), int(title_img.height * scale)), Image.LANCZOS)
    tx = (W - title_img.width) // 2
    ty = 122
    canvas.alpha_composite(title_img, (tx, ty))

    # Chamfered midnight-teal & gold ribbon for "INDONESIA ONLINE"
    rib_w, rib_h = 560, 52
    rx0 = (W - rib_w) // 2
    ry0 = ty + title_img.height - 6
    ribbon = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ribbon)
    pts = [
        (rx0 + 18, ry0),
        (rx0 + rib_w - 18, ry0),
        (rx0 + rib_w, ry0 + rib_h // 2),
        (rx0 + rib_w - 18, ry0 + rib_h),
        (rx0 + 18, ry0 + rib_h),
        (rx0, ry0 + rib_h // 2),
    ]
    rd.polygon(pts, fill=(9, 25, 36, 238), outline=(240, 192, 72, 255))
    # Subtle second outline
    rd.line(pts + [pts[0]], fill=(246, 206, 92, 255), width=3)
    # Small Merah-Putih side dots
    for sx in (rx0 + 34, rx0 + rib_w - 46):
        rd.rectangle((sx, ry0 + 18, sx + 12, ry0 + 25), fill=(235, 38, 42, 255))
        rd.rectangle((sx, ry0 + 25, sx + 12, ry0 + 32), fill=(250, 250, 252, 255))
    canvas = Image.alpha_composite(canvas, ribbon)

    f_sub = load_font(FONT_SUB, 27)
    sub_text = "INDONESIA ONLINE"
    sd = ImageDraw.Draw(canvas)
    # Center spaced letters manually for razor-sharp symmetry inside ribbon
    sub_track = 8
    sub_ws = [max(sd.textbbox((0, 0), c, font=f_sub)[2] - sd.textbbox((0, 0), c, font=f_sub)[0], 11) for c in sub_text]
    total_sub_w = sum(sub_ws) + sub_track * (len(sub_text) - 1)
    sx_cur = (W - total_sub_w) // 2
    bb_ref = sd.textbbox((0, 0), "INDONESIA", font=f_sub)
    sh = bb_ref[3] - bb_ref[1]
    sy_cur = ry0 + (rib_h - sh) // 2 - 4
    for ch, cw in zip(sub_text, sub_ws):
        sd.text((sx_cur, sy_cur), ch, font=f_sub, fill=(255, 242, 196, 255))
        sx_cur += cw + sub_track

    out_path = os.path.join(OUT_BRAND, "galatama_logo_emblem.png")
    master_path = os.path.join(OUT_MASTER, "galatama_logo_emblem_master.png")
    canvas.save(out_path, "PNG")
    canvas.save(master_path, "PNG")
    return canvas


def build_app_icon():
    """Creates commercial 1024x1024 master + 512x512 mobile app icon."""
    S = 1024
    src = Image.open(LELE_KEYART).convert("RGBA")
    # Crop tightly around the heroic leaping Lele Babon + golden water spray + anglers!
    sw, sh = src.size
    # Original lele.png is 1280x720; fish & splash center is around x=0.34*sw, y=0.52*sh
    crop_size = sh
    x0 = int(sw * 0.04)
    crop = src.crop((x0, 0, min(sw, x0 + crop_size), sh)).resize((S, S), Image.LANCZOS)
    crop = ImageEnhance.Contrast(crop).enhance(1.14)
    crop = ImageEnhance.Color(crop).enhance(1.18)
    crop = ImageEnhance.Sharpness(crop).enhance(1.22)

    icon = Image.new("RGBA", (S, S), (9, 22, 32, 255))
    icon.alpha_composite(crop)

    # Rich radial vignette + dark teal bottom band so gold typography pops at 64px!
    overlay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    op = overlay.load()
    for y in range(S):
        yn = y / (S - 1)
        # Bottom smooth dark scrim for title legibility
        bot_a = 0.0
        if yn > 0.62:
            bot_a = min(1.0, ((yn - 0.62) / 0.34) ** 1.35) * 0.88
        for x in range(S):
            xn = x / (S - 1)
            dist = math.hypot((xn - 0.5) * 1.45, (yn - 0.45) * 1.45)
            vig_a = max(0.0, (dist - 0.58) / 0.55) * 0.55
            a = int(min(255, (bot_a + vig_a * (1.0 - bot_a)) * 255))
            op[x, y] = (7, 20, 30, a)
    icon = Image.alpha_composite(icon, overlay)

    # Sculpted rounded-square metallic gold frame (App Store / Play Store emblem style)
    frame = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle((18, 18, S - 18, S - 18), radius=185, outline=(244, 196, 72, 255), width=26)
    fd.rounded_rectangle((34, 34, S - 34, S - 34), radius=170, outline=(255, 240, 174, 210), width=6)
    fd.rounded_rectangle((46, 46, S - 46, S - 46), radius=158, outline=(12, 28, 38, 220), width=6)

    # Small Indonesian Merah-Putih badge at top-center of icon frame
    fd.rounded_rectangle((S // 2 - 74, 24, S // 2 + 74, 52), radius=10, fill=(235, 38, 42, 255))
    fd.rounded_rectangle((S // 2 - 74, 52, S // 2 + 74, 78), radius=10, fill=(250, 250, 252, 255))
    fd.rounded_rectangle((S // 2 - 76, 22, S // 2 + 76, 80), radius=12, outline=(244, 196, 72, 255), width=5)
    icon = Image.alpha_composite(icon, frame)

    # Bold metallic gold "GALATAMA" across lower third
    f_icon = load_font(FONT_HERO, 176)
    title_img = make_metallic_gold_text("GALATAMA", f_icon, stroke_w=12, pad=30, tracking=6)
    if title_img.width > 870:
        sc = 870.0 / title_img.width
        title_img = title_img.resize((int(title_img.width * sc), int(title_img.height * sc)), Image.LANCZOS)
    icon.alpha_composite(title_img, ((S - title_img.width) // 2, 706))

    # Crisp gold "INDONESIA ONLINE" sub-tag
    f_sub = load_font(FONT_SUB, 46)
    sd = ImageDraw.Draw(icon)
    st = "INDONESIA ONLINE"
    bb = sd.textbbox((0, 0), st, font=f_sub)
    sw = bb[2] - bb[0]
    sd.text(((S - sw) // 2 + 2, 888), st, font=f_sub, fill=(4, 12, 20, 230))
    sd.text(((S - sw) // 2, 885), st, font=f_sub, fill=(255, 232, 152, 255))

    # Apply crisp rounded squircle alpha mask for desktop/mobile elegance
    sq_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(sq_mask).rounded_rectangle((8, 8, S - 8, S - 8), radius=196, fill=255)
    icon.putalpha(sq_mask)

    master_path = os.path.join(OUT_MASTER, "galatama_app_icon_master.png")
    icon.save(master_path, "PNG")
    out_512 = icon.resize((512, 512), Image.LANCZOS)
    out_512.save(os.path.join(OUT_BRAND, "galatama_app_icon.png"), "PNG")


def build_boot_splash(logo_emblem):
    """Creates 1280x720 zero-Godot widescreen boot splash key art matching BootSplash.tscn."""
    W, H = 1280, 720
    bg = Image.open(LELE_KEYART).convert("RGBA").resize((W, H), Image.LANCZOS)
    bg = ImageEnhance.Contrast(bg).enhance(1.08)
    bg = ImageEnhance.Color(bg).enhance(1.10)

    # Smooth atmospheric bottom & right scrim so logo and animated loading dock look studio-polished
    scrim = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sp = scrim.load()
    for y in range(H):
        yn = y / (H - 1)
        bot_a = 0.0
        if yn > 0.72:
            bot_a = min(1.0, ((yn - 0.72) / 0.28) ** 1.35) * 0.90
        top_a = max(0.0, (0.14 - yn) / 0.14) * 0.35
        for x in range(W):
            xn = x / (W - 1)
            right_a = 0.0
            if xn > 0.56:
                right_a = min(1.0, ((xn - 0.56) / 0.32) ** 1.2) * 0.42
            a = int(min(255, max(bot_a, top_a, right_a) * 255))
            sp[x, y] = (7, 18, 27, a)
    splash = Image.alpha_composite(bg, scrim)

    # Place official sculpted metallic gold emblem cleanly in right-center dark-teal space (clear of whisker!)
    emb_w = 480
    emb_h = int(logo_emblem.height * (emb_w / logo_emblem.width))
    emb = logo_emblem.resize((emb_w, emb_h), Image.LANCZOS)
    ex = W - emb_w - 36
    ey = 148
    splash.alpha_composite(emb, (ex, ey))

    # Subtle authentic studio tagline beneath logo
    f_tag = load_font(FONT_SUB, 18)
    td = ImageDraw.Draw(splash)
    tag = "SIMULATOR PEMANCINGAN KOMPETITIF ASLI INDONESIA"
    bb = td.textbbox((0, 0), tag, font=f_tag)
    tw = bb[2] - bb[0]
    tx = ex + (emb_w - tw) // 2
    ty = ey + emb_h + 12
    td.text((tx + 1, ty + 2), tag, font=f_tag, fill=(4, 12, 18, 220))
    td.text((tx, ty), tag, font=f_tag, fill=(196, 224, 214, 240))

    # Subtle thin gold frame accent at top edge
    td.rectangle((0, 0, W, 3), fill=(242, 194, 70, 210))

    master_path = os.path.join(OUT_MASTER, "galatama_boot_splash_master.png")
    out_path = os.path.join(OUT_BRAND, "galatama_boot_splash.png")
    splash.convert("RGB").save(master_path, "PNG")
    splash.convert("RGB").save(out_path, "PNG")


if __name__ == "__main__":
    emblem = build_logo_emblem()
    build_app_icon()
    build_boot_splash(emblem)
    print("BRANDING_ASSETS_OK")
