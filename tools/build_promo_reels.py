#!/usr/bin/env python3
"""Builds a high-converting 9:16 (1080x1920, 30fps, ~24.5s) promo Reels / TikTok / Shorts video
for Galatama Indonesia Online using real 3D gameplay clips, HD screens, key art, and real game audio/SFX.
"""
import math
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = Path("/Users/lelouch/galatama")
ASSETS = ROOT / "deploy/playstore_assets"
BRAND = ROOT / "art_source/branding"
AUDIO = ROOT / "client/assets/audio"
VIDEOS = ROOT / "docs/visual-preview"
WORK = Path("/tmp/galatama_reels_build")
WORK.mkdir(parents=True, exist_ok=True)
OUT_MP4 = ASSETS / "galatama_promo_reels_9x16.mp4"

W, H = 1080, 1920
FONT_BOLD = "/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf"
FONT_SUB = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def draw_rounded_box(draw: ImageDraw.ImageDraw, xy, radius: int, fill, outline=None, width: int = 0):
    draw.rounded_rectangle(xy, radius=radius, fill=fill, outline=outline, width=width)


def draw_centered_text(draw: ImageDraw.ImageDraw, y: int, lines: list[str], fnt, fill, stroke_fill=(4, 14, 18, 255), stroke_w: int = 8, line_gap: int = 12):
    cur_y = y
    for line in lines:
        bbox = draw.textbbox((0, 0), line, font=fnt, stroke_width=stroke_w)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
        x = (W - tw) // 2
        draw.text((x, cur_y), line, font=fnt, fill=fill, stroke_width=stroke_w, stroke_fill=stroke_fill)
        cur_y += th + line_gap
    return cur_y


def make_overlay_png(out_path: Path, badge: str, headline_lines: list[str], sub_line: str,
                     accent_rgb=(255, 206, 70), badge_bg=(16, 48, 42, 235),
                     show_phone_frame: bool = True, footer_tag: str = "GALATAMA: 3D FISHING ONLINE"):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)

    # Top & bottom cinematic gradient vignettes so text always pops sharply
    grad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for y in range(0, 620):
        a = int(230 * (1.0 - y / 620.0) ** 1.35)
        gd.line([(0, y), (W, y)], fill=(4, 16, 20, a))
    for y in range(H - 560, H):
        a = int(238 * ((y - (H - 560)) / 560.0) ** 1.25)
        gd.line([(0, y), (W, y)], fill=(4, 16, 20, a))
    im.alpha_composite(grad)
    draw = ImageDraw.Draw(im)

    # Phone bezel border around the center 16:9 gameplay stage (y=620..1200 -> 1016x572)
    if show_phone_frame:
        fx0, fy0, fx1, fy1 = 26, 618, W - 26, 1204
        draw_rounded_box(draw, [fx0 - 4, fy0 - 4, fx1 + 4, fy1 + 4], 34, fill=(0, 0, 0, 0), outline=(*accent_rgb, 235), width=6)
        # Auto-sized crisp red LIVE 3D badge on top-left of frame
        f_tiny = font(FONT_SUB, 24)
        live_txt = "REAL 3D GAMEPLAY"
        lb = draw.textbbox((0, 0), live_txt, font=f_tiny)
        lw = (lb[2] - lb[0]) + 66
        draw_rounded_box(draw, [fx0 + 18, fy0 - 24, fx0 + 18 + lw, fy0 + 22], 22, fill=(215, 36, 42, 248), outline=(255, 255, 255, 230), width=2)
        draw.ellipse([fx0 + 36, fy0 - 9, fx0 + 52, fy0 + 7], fill=(255, 255, 255, 255))
        draw.text((fx0 + 62, fy0 - 15), live_txt, font=f_tiny, fill=(255, 255, 255, 255))

    # Top glowing badge pill (zero tofu emojis — crisp vector diamond accents!)
    f_badge = font(FONT_SUB, 30)
    bb = draw.textbbox((0, 0), badge, font=f_badge)
    bw = (bb[2] - bb[0]) + 96
    bx0 = (W - bw) // 2
    draw_rounded_box(draw, [bx0, 140, bx0 + bw, 206], 33, fill=badge_bg, outline=(*accent_rgb, 245), width=3)
    draw.ellipse([bx0 + 22, 165, bx0 + 36, 179], fill=(*accent_rgb, 255))
    draw.ellipse([bx0 + bw - 36, 165, bx0 + bw - 22, 179], fill=(*accent_rgb, 255))
    draw.text((bx0 + 48, 155), badge, font=f_badge, fill=(*accent_rgb, 255))

    # Big punchy headline
    f_head = font(FONT_BOLD, 96)
    draw_centered_text(draw, 242, headline_lines, f_head, fill=(255, 255, 255, 255), stroke_fill=(4, 18, 22, 255), stroke_w=10, line_gap=14)

    # Bottom highlighted subtitle pill (well separated from footer)
    f_sub = font(FONT_SUB, 35)
    sb = draw.textbbox((0, 0), sub_line, font=f_sub)
    sw = min(W - 64, (sb[2] - sb[0]) + 68)
    sx0 = (W - sw) // 2
    sy0 = 1310 if show_phone_frame else 1350
    draw_rounded_box(draw, [sx0, sy0, sx0 + sw, sy0 + 78], 38, fill=(8, 26, 32, 238), outline=(*accent_rgb, 235), width=3)
    draw_centered_text(draw, sy0 + 18, [sub_line], f_sub, fill=(*accent_rgb, 255), stroke_w=0)

    # Bottom branding bar (clean gap below subtitle pill, above Reels UI safe zone)
    f_foot = font(FONT_SUB, 28)
    draw_centered_text(draw, 1485, [footer_tag], f_foot, fill=(210, 242, 236, 235), stroke_w=4)

    # Mini app icon badge bottom-left of branding
    im.save(out_path, "PNG")


def make_outro_card(out_path: Path):
    # Rich emerald-gold studio outro with full-bleed blurred key art + crisp app icon + Google Play CTA
    bg_src = Image.open(BRAND / "galatama_boot_splash_master.png").convert("RGB")
    bg = ImageOps.fit(bg_src, (W, H), method=Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(18))
    im = bg.convert("RGBA")
    tint = Image.new("RGBA", (W, H), (4, 20, 24, 198))
    im.alpha_composite(tint)
    draw = ImageDraw.Draw(im)

    # Golden glow ring behind icon
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W // 2 - 260, 350, W // 2 + 260, 870], fill=(255, 198, 56, 130))
    glow = glow.filter(ImageFilter.GaussianBlur(60))
    im.alpha_composite(glow)
    draw = ImageDraw.Draw(im)

    # App Icon 380x380 rounded square
    icon = Image.open(ASSETS / "app_icon_512x512.png").convert("RGBA").resize((380, 380), Image.Resampling.LANCZOS)
    mask = Image.new("L", (380, 380), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 380, 380], radius=76, fill=255)
    ix, iy = (W - 380) // 2, 410
    draw_rounded_box(draw, [ix - 8, iy - 8, ix + 388, iy + 388], 82, fill=(255, 210, 74, 255))
    im.paste(icon, (ix, iy), mask)

    # Title & Stars
    f_title = font(FONT_BOLD, 108)
    draw_centered_text(draw, 845, ["GALATAMA", "INDONESIA ONLINE"], f_title, fill=(255, 224, 102, 255), stroke_fill=(6, 18, 22, 255), stroke_w=10, line_gap=8)

    f_sub = font(FONT_SUB, 36)
    draw_centered_text(draw, 1110, ["50 PEMAIN ONLINE · RACIK UMPAN · OFFLINE & ONLINE"], f_sub, fill=(224, 250, 244, 255), stroke_w=4)

    # Big Google Play CTA Button
    bx0, by0, bx1, by1 = 140, 1225, W - 140, 1365
    draw_rounded_box(draw, [bx0, by0, bx1, by1], 68, fill=(28, 178, 112, 255), outline=(255, 232, 130, 255), width=6)
    f_cta = font(FONT_BOLD, 68)
    draw_centered_text(draw, by0 + 34, ["DOWNLOAD GRATIS DI GOOGLE PLAY"], f_cta, fill=(255, 255, 255, 255), stroke_fill=(8, 46, 32, 255), stroke_w=5)

    # Feature pills below CTA (zero tofu star glyphs)
    f_pill = font(FONT_SUB, 30)
    draw_centered_text(draw, 1425, ["RINGAN DI SEMUA HP ANDROID  •  5 BAHASA"], f_pill, fill=(255, 220, 110, 255), stroke_w=4)

    im.convert("RGB").save(out_path, "PNG")


def run(cmd: list[str]):
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def build_still_scene(img_path: Path, overlay_path: Path, out_mp4: Path, dur: float,
                      zoom_start: float = 1.0, zoom_end: float = 1.12, full_bleed: bool = False):
    frames = int(round(dur * 30))
    z_step = (zoom_end - zoom_start) / max(1, frames)
    if full_bleed:
        # Full-bleed vertical hero zoom centered on giant catfish & anglers (left-shifted to avoid right-side logo text)
        fc = (
            f"[0:v]scale=-1:1920:flags=lanczos,crop=1080:1920:iw*0.18:0,"
            f"zoompan=z='min({zoom_end:.4f},{zoom_start:.4f}+on*{z_step:.6f})':"
            f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={frames}:s=1080x1920:fps=30,format=rgba[bg];"
            f"[bg][1:v]overlay=0:0,format=yuv420p[v]"
        )
    else:
        # Blurred atmospheric 9:16 background + sharp 16:9 zoomed gameplay inside center phone bezel (1020x574 at y=624)
        fc = (
            f"[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=24:6,eq=brightness=-0.18:saturation=1.15[bg];"
            f"[0:v]scale=1920:1080,zoompan=z='min({zoom_end:.4f},{zoom_start:.4f}+on*{z_step:.6f})':"
            f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={frames}:s=1020x574:fps=30[fg];"
            f"[bg][fg]overlay=30:624[comp];"
            f"[comp][1:v]overlay=0:0,format=yuv420p[v]"
        )
    run([
        "ffmpeg", "-y",
        "-loop", "1", "-t", f"{dur:.2f}", "-i", str(img_path),
        "-loop", "1", "-t", f"{dur:.2f}", "-i", str(overlay_path),
        "-filter_complex", fc,
        "-map", "[v]", "-t", f"{dur:.2f}", "-r", "30",
        "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ])


def build_video_scene(vid_path: Path, ss: float, overlay_path: Path, out_mp4: Path, dur: float):
    # Real live 3D gameplay clip framed inside glowing phone bezel over live blurred pond backdrop!
    fc = (
        f"[0:v]fps=30,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=22:6,eq=brightness=-0.16:saturation=1.18[bg];"
        f"[0:v]fps=30,scale=1020:574:flags=lanczos[fg];"
        f"[bg][fg]overlay=30:624[comp];"
        f"[comp][1:v]overlay=0:0,format=yuv420p[v]"
    )
    run([
        "ffmpeg", "-y",
        "-ss", f"{ss:.2f}", "-t", f"{dur:.2f}", "-i", str(vid_path),
        "-loop", "1", "-t", f"{dur:.2f}", "-i", str(overlay_path),
        "-filter_complex", fc,
        "-map", "[v]", "-t", f"{dur:.2f}", "-r", "30",
        "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p",
        str(out_mp4),
    ])


def main():
    print("1. Rendering crisp typography & glassmorphic overlays...")
    make_overlay_png(
        WORK / "ov1.png",
        "SIMULATOR GALATAMA #1 INDONESIA",
        ["BUKAN GAME MANCING", "PENCET LANGSUNG DAPAT!"],
        "Salah racik umpan? Ikan benar-benar kabur!",
        accent_rgb=(255, 206, 68),
        show_phone_frame=False,
    )
    make_overlay_png(
        WORK / "ov2.png",
        "RACIK UMPAN OPLOSAN",
        ["RACIK 14 BAHAN ASLI", "ATUR AIR & ESSEN!"],
        "Pelet · Kroto · Cacing · Overdosis Essen = ZONK!",
        accent_rgb=(92, 244, 178),
    )
    make_overlay_png(
        WORK / "ov3.png",
        "LIVE 50 LAPAK ONLINE",
        ["UNDI LAPAK #1–#50", "SEPERTI EMPANG ASLI!"],
        "Bedakan gesrek senar vs sambaran asli!",
        accent_rgb=(104, 224, 255),
    )
    make_overlay_png(
        WORK / "ov4.png",
        "DUEL TARIK-ULUR REALISTIS",
        ["ASAL TARIK BABON?", "SENAR PUTUS & PATAH!"],
        "Mainkan Drag Reel, Pompa Joran & Arahkan Ikan!",
        accent_rgb=(255, 112, 86),
    )
    make_overlay_png(
        WORK / "ov5.png",
        "JURI RESMI GALATAMA",
        ["SAH KAIL DI MULUT!", "FOUL-HOOK = 0 POIN!"],
        "Timbangan 360° · 8 Spesies Babon · Catch & Release",
        accent_rgb=(255, 214, 78),
    )
    make_overlay_png(
        WORK / "ov6.png",
        "KOMPETISI DUNIA & KLAN",
        ["TURNAMEN 50 PEMAIN", "DUEL 1V1 & CLAN WAR 5V5"],
        "5 Kolam · Offline & Online · Ringan di Semua HP!",
        accent_rgb=(255, 206, 68),
    )
    make_outro_card(WORK / "outro.png")

    print("2. Rendering 7 dynamic video segments (1080x1920 @ 30fps)...")
    segs = [
        (WORK / "s1.mp4", 3.3),
        (WORK / "s2.mp4", 3.6),
        (WORK / "s3.mp4", 3.8),
        (WORK / "s4.mp4", 4.0),
        (WORK / "s5.mp4", 3.5),
        (WORK / "s6.mp4", 3.2),
        (WORK / "s7.mp4", 3.4),
    ]
    build_still_scene(BRAND / "galatama_boot_splash_master.png", WORK / "ov1.png", segs[0][0], segs[0][1], 1.02, 1.18, full_bleed=True)
    build_still_scene(ASSETS / "03_bait_crafting.png", WORK / "ov2.png", segs[1][0], segs[1][1], 1.00, 1.10)
    build_video_scene(VIDEOS / "galatama-pond.mp4", 2.0, WORK / "ov3.png", segs[2][0], segs[2][1])
    build_video_scene(VIDEOS / "galatama-reel.mp4", 10.0, WORK / "ov4.png", segs[3][0], segs[3][1])
    build_still_scene(ASSETS / "02_weighin_360.png", WORK / "ov5.png", segs[4][0], segs[4][1], 1.00, 1.10)
    build_still_scene(ASSETS / "08_podium_champions.png", WORK / "ov6.png", segs[5][0], segs[5][1], 1.00, 1.08)
    # Outro gentle zoom pulse
    outro_frames = int(round(segs[6][1] * 30))
    run([
        "ffmpeg", "-y", "-loop", "1", "-t", f"{segs[6][1]:.2f}", "-i", str(WORK / "outro.png"),
        "-vf", f"zoompan=z='min(1.06,1.0+on*0.0006)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={outro_frames}:s=1080x1920:fps=30,format=yuv420p",
        "-r", "30", "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p",
        str(segs[6][0]),
    ])

    print("3. Cross-fading segments & mixing real game BGM + SFX...")
    # xfade chain (0.28s punchy transitions between 7 scenes)
    xf = 0.28
    offsets = []
    acc = 0.0
    for i in range(len(segs) - 1):
        acc += segs[i][1] - xf
        offsets.append(acc)
    total_dur = acc + segs[-1][1]

    v_filter = (
        f"[0:v][1:v]xfade=transition=smoothleft:duration={xf}:offset={offsets[0]:.2f}[v1];"
        f"[v1][2:v]xfade=transition=wipeleft:duration={xf}:offset={offsets[1]:.2f}[v2];"
        f"[v2][3:v]xfade=transition=fadefast:duration={xf}:offset={offsets[2]:.2f}[v3];"
        f"[v3][4:v]xfade=transition=smoothup:duration={xf}:offset={offsets[3]:.2f}[v4];"
        f"[v4][5:v]xfade=transition=slideleft:duration={xf}:offset={offsets[4]:.2f}[v5];"
        f"[v5][6:v]xfade=transition=fade:duration={xf}:offset={offsets[5]:.2f},format=yuv420p[vout]"
    )
    merged_v = WORK / "video_only.mp4"
    cmd_v = ["ffmpeg", "-y"]
    for p, _ in segs:
        cmd_v += ["-i", str(p)]
    cmd_v += [
        "-filter_complex", v_filter,
        "-map", "[vout]", "-r", "30",
        "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
        str(merged_v),
    ]
    run(cmd_v)

    # Mix real game soundtrack (fight_bgm_babon looped + lobby_bgm_nusantara outro) + timed real SFX!
    # Audio inputs:
    # 0: merged_v
    # 1: fight_bgm_babon.ogg (looped 0..total_dur)
    # 2: bobber_splash.wav (@ 0.2s)
    # 3: bait_knead_mix.wav (@ 3.4s)
    # 4: cast_whoosh.wav (@ 6.8s)
    # 5: bite_alarm_strike.wav (@ 9.0s)
    # 6: hook_set_whip.wav (@ 10.3s)
    # 7: reel_drag_clicker_loop.wav (@ 10.8s, 2.8s)
    # 8: fish_thrash_splash.wav (@ 11.8s)
    # 9: weigh_valid_fanfare.wav (@ 14.0s)
    # 10: camera_shutter.wav (@ 15.8s)
    # 11: lapak_draw_drum.wav (@ 17.5s)
    a_filter = (
        f"[1:a]aloop=loop=-1:size=2000000,atrim=0:{total_dur:.2f},volume=0.58,afade=t=in:st=0:d=0.4,afade=t=out:st={total_dur-1.4:.2f}:d=1.4[bgm];"
        f"[2:a]adelay=200|200,volume=0.90[s1];"
        f"[3:a]adelay=3400|3400,volume=0.85[s2];"
        f"[4:a]adelay=6800|6800,volume=0.85[s3];"
        f"[5:a]adelay=8800|8800,volume=0.90[s4];"
        f"[6:a]adelay=10200|10200,volume=0.95[s5];"
        f"[7:a]atrim=0:2.6,adelay=10700|10700,volume=0.52[s6];"
        f"[8:a]adelay=11800|11800,volume=0.80[s7];"
        f"[9:a]adelay=13900|13900,volume=0.95[s8];"
        f"[10:a]adelay=15800|15800,volume=0.85[s9];"
        f"[11:a]adelay=17400|17400,volume=0.85[s10];"
        f"[bgm][s1][s2][s3][s4][s5][s6][s7][s8][s9][s10]amix=inputs=11:duration=first:dropout_transition=0:normalize=0,"
        f"alimiter=limit=0.95[aout]"
    )
    run([
        "ffmpeg", "-y",
        "-i", str(merged_v),
        "-i", str(AUDIO / "fight_bgm_babon.ogg"),
        "-i", str(AUDIO / "bobber_splash.wav"),
        "-i", str(AUDIO / "bait_knead_mix.wav"),
        "-i", str(AUDIO / "cast_whoosh.wav"),
        "-i", str(AUDIO / "bite_alarm_strike.wav"),
        "-i", str(AUDIO / "hook_set_whip.wav"),
        "-i", str(AUDIO / "reel_drag_clicker_loop.wav"),
        "-i", str(AUDIO / "fish_thrash_splash.wav"),
        "-i", str(AUDIO / "weigh_valid_fanfare.wav"),
        "-i", str(AUDIO / "camera_shutter.wav"),
        "-i", str(AUDIO / "lapak_draw_drum.wav"),
        "-filter_complex", a_filter,
        "-map", "0:v", "-map", "[aout]",
        "-t", f"{total_dur:.2f}",
        "-c:v", "copy",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-movflags", "+faststart",
        str(OUT_MP4),
    ])

    # Extract 6 preview frames across the final video for visual QA!
    for idx, ts in enumerate([1.2, 4.8, 8.5, 12.0, 15.4, 21.8], start=1):
        run(["ffmpeg", "-y", "-ss", f"{ts:.1f}", "-i", str(OUT_MP4), "-vframes", "1", str(WORK / f"qa_{idx}.jpg")])

    print(f"DONE: {OUT_MP4} ({OUT_MP4.stat().st_size / (1024*1024):.2f} MB, duration={total_dur:.2f}s)")


if __name__ == "__main__":
    main()
