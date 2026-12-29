#!/usr/bin/env python3
"""
Generates 6 authentic Indonesian Galatama TOA Panitia megaphone announcements (.ogg)
using macOS Indonesian TTS (Damayanti) + ffmpeg outdoor megaphone acoustic DSP
(chime intro + 480-3100Hz horn bandpass + compression + open-air slapback echo),
and polishes key water/reel SFX with multi-band acoustic mastering.
"""
import os
import subprocess
import tempfile

AUDIO_DIR = os.path.join(os.path.dirname(__file__), "..", "client", "assets", "audio")
CHIME_WAV = os.path.join(AUDIO_DIR, "toa_panitia_chime.wav")

TOA_LINES = [
    ("toa_session_start.ogg", "Perhatian peserta Galatama! Sesi memancing dimulai, selamat berlomba!"),
    ("toa_babon_alert.ogg", "Perhatian! Indukan babon terangkat! Panitia segera menuju timbangan!"),
    ("toa_valid_catch.ogg", "Sah! Kail masuk di mulut! Berat ikan dicatat di papan klasemen!"),
    ("toa_foul_hook.ogg", "Mohon maaf, kail di luar mulut. Tangkapan tidak sah, harap ikan dilepas kembali!"),
    ("toa_new_record.ogg", "Luar biasa! Rekor baru kolam tercipta! Selamat kepada pemancing!"),
    ("toa_final_countdown.ogg", "Perhatian peserta! Waktu tersisa segera habis, selesaikan tarikan Anda!"),
]

SFX_MASTER_FILTERS = {
    "bobber_splash.wav": "highpass=f=120,equalizer=f=950:width_type=q:width=1.2:g=4.5,equalizer=f=3600:width_type=q:width=1.4:g=3.0,aecho=0.8:0.7:28|62:0.25|0.12,loudnorm=I=-16:TP=-1.5:LRA=8",
    "chum_splash.wav": "lowshelf=f=220:g=4.0,equalizer=f=820:width_type=q:width=1.1:g=4.0,aecho=0.8:0.72:35|78:0.30|0.14,loudnorm=I=-15:TP=-1.5:LRA=8",
    "fish_thrash_splash.wav": "highpass=f=110,equalizer=f=1400:width_type=q:width=1.0:g=4.5,equalizer=f=4200:width_type=q:width=1.5:g=3.5,aecho=0.8:0.7:24|55:0.28|0.12,loudnorm=I=-14:TP=-1.5:LRA=7",
    "reel_drag_clicker_loop.wav": "highpass=f=650,equalizer=f=2800:width_type=q:width=1.5:g=5.0,equalizer=f=5800:width_type=q:width=1.8:g=3.5,acompressor=threshold=-18dB:ratio=3:attack=2:release=40,loudnorm=I=-16:TP=-1.5:LRA=7",
    "line_tension_whine_loop.wav": "highpass=f=420,equalizer=f=1900:width_type=q:width=2.0:g=4.0,acompressor=threshold=-20dB:ratio=3:attack=5:release=60,loudnorm=I=-18:TP=-1.5:LRA=7",
}


def run(cmd):
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def generate_toa_announcements():
    os.makedirs(AUDIO_DIR, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for fname, text in TOA_LINES:
            raw_aiff = os.path.join(tmp, fname + ".aiff")
            voice_wav = os.path.join(tmp, fname + ".wav")
            out_ogg = os.path.join(AUDIO_DIR, fname)

            # 1. Speak Indonesian line via macOS Damayanti at crisp tournament announcer pace
            run(["say", "-v", "Damayanti", "-r", "188", "-o", raw_aiff, text])

            # 2. Apply authentic outdoor TOA horn megaphone acoustic chain
            megaphone_fx = (
                "aresample=24000,"
                "highpass=f=480,lowpass=f=3200,"
                "equalizer=f=1450:width_type=q:width=1.1:g=5.5,"
                "acompressor=threshold=-16dB:ratio=4.5:attack=4:release=55,"
                "aecho=0.82:0.75:58|128:0.26|0.12,"
                "volume=1.35"
            )
            run(["ffmpeg", "-y", "-i", raw_aiff, "-af", megaphone_fx, "-ac", "1", "-ar", "24000", voice_wav])

            # 3. Prefix with signature TOA chime (trimmed to 0.52s) if available & encode compact Ogg Vorbis
            if os.path.exists(CHIME_WAV):
                fc = (
                    "[0:a]aformat=sample_rates=24000:channel_layouts=stereo,atrim=0:0.52,afade=t=out:st=0.40:d=0.12,volume=0.72[ch];"
                    "[1:a]aformat=sample_rates=24000:channel_layouts=stereo[vo];"
                    "[ch][vo]concat=n=2:v=0:a=1[out]"
                )
                run([
                    "ffmpeg", "-y", "-i", CHIME_WAV, "-i", voice_wav,
                    "-filter_complex", fc, "-map", "[out]",
                    "-c:a", "vorbis", "-strict", "-2", "-b:a", "64k", out_ogg
                ])
            else:
                run(["ffmpeg", "-y", "-i", voice_wav, "-ac", "2", "-c:a", "vorbis", "-strict", "-2", "-b:a", "64k", out_ogg])

            sz = os.path.getsize(out_ogg)
            print(f"GENERATED {fname}: {sz // 1024} KB")


def master_key_sfx():
    with tempfile.TemporaryDirectory() as tmp:
        for fname, af in SFX_MASTER_FILTERS.items():
            src = os.path.join(AUDIO_DIR, fname)
            if not os.path.exists(src):
                continue
            dst = os.path.join(tmp, fname)
            run(["ffmpeg", "-y", "-i", src, "-af", af, "-ar", "22050", "-ac", "1", "-c:a", "pcm_s16le", dst])
            os.replace(dst, src)
            print(f"MASTERED {fname}: {os.path.getsize(src) // 1024} KB")


if __name__ == "__main__":
    generate_toa_announcements()
    master_key_sfx()
    print("ALL_AUDIO_UPGRADES_DONE")
