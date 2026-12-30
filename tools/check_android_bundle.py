"""Sanity check the unsigned release produced by CI."""
from pathlib import Path
import sys
import zipfile


with zipfile.ZipFile(sys.argv[1]) as bundle:
    bad = bundle.testzip()
    if bad:
        sys.exit(f"Corrupt entry {bad}")
    names = set(bundle.namelist())
    for arch in ("arm64-v8a", "armeabi-v7a"):
        if f"base/lib/{arch}/libgodot_android.so" not in names:
            sys.exit(f"Missing Godot library for {arch}")
    for lang in ("id", "en", "th", "vi", "pt"):
        path = Path("assets/locales") / f"{lang}.json"
        if bundle.read(f"assetPackInstallTime/assets/{path}") != (Path("client") / path).read_bytes():
            sys.exit(f"Locale mismatch for {lang}")
    dex = [bundle.read(name) for name in names if name.endswith(".dex")]
    for cls in ("com/godot/game/Galatama", "com/android/billingclient/api/BillingClient",
                "com/google/android/gms/ads/MobileAds", "com/google/android/ump/UserMessagingPlatform",
                "androidx/credentials/CredentialManager"):
        if not any(f"L{cls};".encode() in data for data in dex):
            sys.exit(f"Missing Android class {cls}")
    if any(name.upper().endswith((".JKS", ".KEYSTORE", ".RSA", ".DSA", ".EC")) for name in names):
        sys.exit("Unexpected key or signature in unsigned QA bundle")
    print(f"Android bundle verified with {len(dex)} DEX files")
