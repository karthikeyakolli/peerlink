import os
import shutil
import hashlib
import re

APK_SRC = r"android\app\flutter\build\app\outputs\flutter-apk\app-release.apk"
DIST_DIR = "dist_share"
APK_TARGETS = [
    os.path.join(DIST_DIR, "app-release.apk"),
    os.path.join(DIST_DIR, "peerlink-android-1.0.0-rc1.apk"),
    os.path.join(DIST_DIR, "peerlink-android-release.apk"),
    os.path.join(DIST_DIR, "peerlink-universal-release.apk"),
]

if not os.path.exists(APK_SRC):
    print(f"Error: {APK_SRC} does not exist!")
    exit(1)

# Calculate SHA256
def sha256_file(filepath):
    h = hashlib.sha256()
    with open(filepath, 'rb') as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()

apk_hash = sha256_file(APK_SRC)
apk_size_bytes = os.path.getsize(APK_SRC)
apk_size_mb = apk_size_bytes / (1024 * 1024)

print(f"APK Size: {apk_size_mb:.1f} MB ({apk_size_bytes} bytes)")
print(f"APK SHA256: {apk_hash}")

for target in APK_TARGETS:
    shutil.copy2(APK_SRC, target)
    print(f"Copied to {target}")

# Update dist_share/index.html
index_path = os.path.join(DIST_DIR, "index.html")
if os.path.exists(index_path):
    with open(index_path, "r", encoding="utf-8") as f:
        html = f.read()

    # Update Android card metadata and download link
    html = re.sub(r'<span class="file-meta">[\d\.]+ MB • APK RELEASE</span>',
                  f'<span class="file-meta">{apk_size_mb:.1f} MB • APK RELEASE</span>', html)
    html = re.sub(r'href="/app-release\.apk\?v=[^"]*"',
                  r'href="/app-release.apk?v=20261122_unified_radar_nodrawer"', html)
    html = re.sub(r'Download Android APK — Latest Release \([\d\.]+ MB\)',
                  f'Download Android APK — Latest Release ({apk_size_mb:.1f} MB)', html)

    # Replace Android card SHA-256 (the first hash in the page)
    hashes = list(re.finditer(r'SHA-256:\s*<code>([a-f0-9]{64})</code>', html))
    if len(hashes) >= 1:
        start, end = hashes[0].span(1)
        html = html[:start] + apk_hash + html[end:]

    with open(index_path, "w", encoding="utf-8") as f:
        f.write(html)
    print("Updated dist_share/index.html with fresh Android APK metadata.")
