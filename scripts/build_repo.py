#!/usr/bin/env python3
"""Generate a standards-compliant Sileo/Zebra Rootless APT repository + download landing page."""

import argparse
import bz2
import glob
import gzip
import hashlib
import os
import shutil
from datetime import datetime, timezone


def file_hashes(path: str):
    md5 = hashlib.md5()
    sha1 = hashlib.sha1()
    sha256 = hashlib.sha256()
    size = 0
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            size += len(chunk)
            md5.update(chunk)
            sha1.update(chunk)
            sha256.update(chunk)
    return size, md5.hexdigest(), sha1.hexdigest(), sha256.hexdigest()


def parse_control(path: str) -> dict:
    fields = {}
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or ":" not in line:
                continue
            k, v = line.split(":", 1)
            fields[k.strip()] = v.strip()
    return fields


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--deb-dir", required=True)
    ap.add_argument("--control", required=True)
    ap.add_argument("--icon", required=True)
    ap.add_argument("--template", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    out = args.out
    if os.path.exists(out):
        shutil.rmtree(out)
    debs_out = os.path.join(out, "debs")
    dl_out = os.path.join(out, "downloads")
    os.makedirs(debs_out, exist_ok=True)
    os.makedirs(dl_out, exist_ok=True)

    ctrl = parse_control(args.control)
    version = ctrl.get("Version", "3.3.0")
    pkg_id = ctrl.get("Package", "com.research.syslocsim")
    pkg_name = ctrl.get("Name", "Mas")
    arch = ctrl.get("Architecture", "iphoneos-arm64")
    desc = ctrl.get("Description", "iOS Rootless 系统级定位与拟真跑步工具")
    section = ctrl.get("Section", "Utilities")
    maintainer = ctrl.get("Maintainer", "Developer")
    author = ctrl.get("Author", "Developer")

    debs = sorted(glob.glob(os.path.join(args.deb_dir, "*.deb")), key=os.path.getmtime, reverse=True)
    if not debs:
        raise RuntimeError(f"No .deb files found in {args.deb_dir}")
    latest_deb = debs[0]
    deb_filename = os.path.basename(latest_deb)
    deb_dest = os.path.join(debs_out, deb_filename)
    shutil.copy2(latest_deb, deb_dest)

    tipas = sorted(glob.glob(os.path.join(args.deb_dir, "*.tipa")), key=os.path.getmtime, reverse=True)
    tipa_filename = ""
    if tipas:
        tipa_filename = os.path.basename(tipas[0])
        shutil.copy2(tipas[0], os.path.join(dl_out, tipa_filename))

    if os.path.isfile(args.icon):
        shutil.copy2(args.icon, os.path.join(out, "CydiaIcon.png"))

    size, md5, sha1, sha256 = file_hashes(deb_dest)

    packages_content = (
        f"Package: {pkg_id}\n"
        f"Name: {pkg_name}\n"
        f"Version: {version}\n"
        f"Architecture: {arch}\n"
        f"Maintainer: {maintainer}\n"
        f"Author: {author}\n"
        f"Section: {section}\n"
        f"Description: {desc}\n"
        f"Filename: debs/{deb_filename}\n"
        f"Installed-Size: {ctrl.get('Installed-Size', '1200')}\n"
        f"Size: {size}\n"
        f"MD5sum: {md5}\n"
        f"SHA1: {sha1}\n"
        f"SHA256: {sha256}\n\n"
    ).encode("utf-8")

    pkg_path = os.path.join(out, "Packages")
    pkg_gz_path = os.path.join(out, "Packages.gz")
    pkg_bz2_path = os.path.join(out, "Packages.bz2")

    with open(pkg_path, "wb") as f:
        f.write(packages_content)
    with gzip.open(pkg_gz_path, "wb") as f:
        f.write(packages_content)
    with open(pkg_bz2_path, "wb") as f:
        f.write(bz2.compress(packages_content))

    md5_lines = []
    sha256_lines = []
    for rel in ["Packages", "Packages.gz", "Packages.bz2"]:
        sz, m5, _, s256 = file_hashes(os.path.join(out, rel))
        md5_lines.append(f" {m5} {sz} {rel}")
        sha256_lines.append(f" {s256} {sz} {rel}")

    now_rfc = datetime.now(timezone.utc).strftime("%a, %d %b %Y %H:%M:%S +0000")
    release_content = (
        f"Origin: {pkg_name} Repo\n"
        f"Label: {pkg_name} Repo\n"
        f"Suite: stable\n"
        f"Version: 1.0\n"
        f"Codename: ios\n"
        f"Architectures: {arch}\n"
        f"Components: main\n"
        f"Date: {now_rfc}\n"
        f"Description: {pkg_name} (SysLocSim) Rootless 越狱与巨魔商店官方源\n"
        f"MD5Sum:\n" + "\n".join(md5_lines) + "\n"
        f"SHA256:\n" + "\n".join(sha256_lines) + "\n"
    )
    with open(os.path.join(out, "Release"), "w", encoding="utf-8") as f:
        f.write(release_content)

    # Render landing page
    with open(args.template, "r", encoding="utf-8") as f:
        html = f.read()
    size_kb = f"{size / 1024.0:.0f} KB"
    build_date = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    html = (
        html.replace("{{VERSION}}", version)
            .replace("{{DEB_URL}}", f"debs/{deb_filename}")
            .replace("{{TIPA_URL}}", f"downloads/{tipa_filename}" if tipa_filename else "#")
            .replace("{{DEB_SIZE}}", size_kb)
            .replace("{{BUILD_DATE}}", build_date)
    )
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)

    # Prevent GitHub Pages Jekyll from ignoring files
    with open(os.path.join(out, ".nojekyll"), "w", encoding="utf-8") as f:
        f.write("")

    print(f"[OK] Built Sileo repo in {out}/ (v{version}, deb={deb_filename}, tipa={tipa_filename})")


if __name__ == "__main__":
    main()
