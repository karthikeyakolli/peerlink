import os
import shutil
import zipfile
import hashlib
import re

RELEASE_DIR = r"windows\app\flutter\build\windows\x64\runner\Release"
DIST_DIR = "dist_share"
EXE_NAME = "peerlink.exe"
ZIP_NAME = "peerlink-windows-1.0.0-rc1.zip"
ZIP_ALIAS = "peerlink-windows-x64.zip"

os.makedirs(DIST_DIR, exist_ok=True)

# 1. Copy peerlink.exe
src_exe = os.path.join(RELEASE_DIR, EXE_NAME)
dst_exe = os.path.join(DIST_DIR, EXE_NAME)
shutil.copy2(src_exe, dst_exe)
print(f"Copied {src_exe} to {dst_exe}")

# 2. Create zip archive
dst_zip = os.path.join(DIST_DIR, ZIP_NAME)
with zipfile.ZipFile(dst_zip, 'w', zipfile.ZIP_DEFLATED) as zipf:
    for root, dirs, files in os.walk(RELEASE_DIR):
        for file in files:
            full_path = os.path.join(root, file)
            rel_path = os.path.relpath(full_path, RELEASE_DIR)
            zipf.write(full_path, rel_path)
print(f"Compressed {RELEASE_DIR} into {dst_zip}")

# 3. Copy alias zip
dst_alias = os.path.join(DIST_DIR, ZIP_ALIAS)
shutil.copy2(dst_zip, dst_alias)
print(f"Copied {dst_zip} to {dst_alias}")

# 4. Calculate SHA-256
def sha256_file(filepath):
    h = hashlib.sha256()
    with open(filepath, 'rb') as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()

exe_hash = sha256_file(dst_exe)
zip_hash = sha256_file(dst_zip)
zip_size_mb = os.path.getsize(dst_zip) / (1024 * 1024)

print(f"EXE SHA256: {exe_hash}")
print(f"ZIP SHA256: {zip_hash}")
print(f"ZIP SIZE: {zip_size_mb:.1f} MB")

# 5. Update dist_share/index.html
index_path = os.path.join(DIST_DIR, "index.html")
if os.path.exists(index_path):
    with open(index_path, "r", encoding="utf-8") as f:
        html = f.read()

    # Update Windows card metadata, download link and hash
    html = re.sub(r'<span class="file-meta file-meta-blue">[\d\.]+ MB • ZIP RELEASE</span>',
                  f'<span class="file-meta file-meta-blue">{zip_size_mb:.1f} MB • ZIP RELEASE</span>', html)
    html = re.sub(r'href="/peerlink-windows-1\.0\.0-rc1\.zip\?v=[^"]*"',
                  r'href="/peerlink-windows-1.0.0-rc1.zip?v=20261122_unified_radar_nodrawer"', html)
    html = re.sub(r'Download Windows Package — Latest Release \([\d\.]+ MB\)',
                  f'Download Windows Package — Latest Release ({zip_size_mb:.1f} MB)', html)
    
    # Replace windows card SHA-256 hash (the second hash in the page)
    # The first is android APK hash, the second is windows zip hash
    hashes = list(re.finditer(r'SHA-256:\s*<code>([a-f0-9]{64})</code>', html))
    if len(hashes) >= 2:
        start, end = hashes[1].span(1)
        html = html[:start] + zip_hash + html[end:]

    with open(index_path, "w", encoding="utf-8") as f:
        f.write(html)
    print("Updated dist_share/index.html successfully.")
