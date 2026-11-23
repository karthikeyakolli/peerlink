import os
import shutil
import hashlib
import re

DIST_DIR = "dist_share"
UNIVERSAL_SRC = r"android\app\flutter\build\app\outputs\flutter-apk\app-release.apk"
ARM64_SRC = r"android\app\flutter\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
ARMV7_SRC = r"android\app\flutter\build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk"
X86_64_SRC = r"android\app\flutter\build\app\outputs\flutter-apk\app-x86_64-release.apk"

def sha256_file(filepath):
    h = hashlib.sha256()
    with open(filepath, 'rb') as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()

# 1. Process ARM64-v8a APK (Optimized for modern Android devices)
arm64_info = None
if os.path.exists(ARM64_SRC):
    arm64_hash = sha256_file(ARM64_SRC)
    arm64_bytes = os.path.getsize(ARM64_SRC)
    arm64_mb = arm64_bytes / (1024 * 1024)
    arm64_info = {
        'hash': arm64_hash,
        'bytes': arm64_bytes,
        'mb': arm64_mb,
    }
    print(f"ARM64-v8a APK Size: {arm64_mb:.1f} MB ({arm64_bytes} bytes)")
    print(f"ARM64-v8a SHA256: {arm64_hash}")
    for name in [
        "app-arm64-v8a-release.apk",
        "peerlink-arm64-v8a-release.apk",
        "peerlink-arm64-v8a.apk",
        "peerlink.apk",
        "peerlink-android.apk",
        "peerlink-release.apk"
    ]:
        shutil.copy2(ARM64_SRC, os.path.join(DIST_DIR, name))

# 2. Process ARMv7 APK
if os.path.exists(ARMV7_SRC):
    for name in ["app-armeabi-v7a-release.apk", "peerlink-android-armeabi-v7a-release.apk"]:
        shutil.copy2(ARMV7_SRC, os.path.join(DIST_DIR, name))
    print(f"Updated ARMv7 APKs in {DIST_DIR}")

# 3. Process x86_64 APK
if os.path.exists(X86_64_SRC):
    for name in ["app-x86_64-release.apk", "peerlink-android-x86_64-release.apk"]:
        shutil.copy2(X86_64_SRC, os.path.join(DIST_DIR, name))
    print(f"Updated x86_64 APKs in {DIST_DIR}")

# 4. Process Universal APK
universal_info = None
if os.path.exists(UNIVERSAL_SRC):
    uni_hash = sha256_file(UNIVERSAL_SRC)
    uni_bytes = os.path.getsize(UNIVERSAL_SRC)
    uni_mb = uni_bytes / (1024 * 1024)
    universal_info = {
        'hash': uni_hash,
        'bytes': uni_bytes,
        'mb': uni_mb,
    }
    print(f"Universal APK Size: {uni_mb:.1f} MB ({uni_bytes} bytes)")
    print(f"Universal SHA256: {uni_hash}")
    for target_name in ["app-release.apk", "peerlink-android-1.0.0-rc1.apk", "peerlink-android-1.0.0-rc2.apk", "peerlink-android-release.apk", "peerlink-universal-release.apk"]:
        shutil.copy2(UNIVERSAL_SRC, os.path.join(DIST_DIR, target_name))

# 3. Update dist_share/index.html with fresh cards
index_path = os.path.join(DIST_DIR, "index.html")
if os.path.exists(index_path) and (arm64_info or universal_info):
    with open(index_path, "r", encoding="utf-8") as f:
        html = f.read()

    if arm64_info:
        html = re.sub(
            r'id="arm64-size">[\d\.]+ MB',
            f'id="arm64-size">{arm64_info["mb"]:.1f} MB',
            html
        )
        html = re.sub(
            r'id="arm64-btn">Download Android APK — Recommended \(ARM64\) \([\d\.]+ MB\)',
            f'id="arm64-btn">Download Android APK — Recommended (ARM64) ({arm64_info["mb"]:.1f} MB)',
            html
        )
        html = re.sub(
            r'id="arm64-hash">([a-f0-9]{64})<',
            f'id="arm64-hash">{arm64_info["hash"]}<',
            html
        )

    if universal_info:
        html = re.sub(
            r'id="universal-size">[\d\.]+ MB',
            f'id="universal-size">{universal_info["mb"]:.1f} MB',
            html
        )
        html = re.sub(
            r'id="universal-btn">Download Universal APK \([\d\.]+ MB\)',
            f'id="universal-btn">Download Universal APK ({universal_info["mb"]:.1f} MB)',
            html
        )
        html = re.sub(
            r'id="universal-hash">([a-f0-9]{64})<',
            f'id="universal-hash">{universal_info["hash"]}<',
            html
        )

    with open(index_path, "w", encoding="utf-8") as f:
        f.write(html)
    print("Updated dist_share/index.html with fresh split and universal metadata.")
