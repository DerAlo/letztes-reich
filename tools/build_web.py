#!/usr/bin/env python3
"""Baut die Browser-Version nach build/web/.

  python3 tools/build_web.py [--godot godot] [--tex 512] [--tex-hero 1024] [--serve]

Arbeitet auf einer Kopie unter build/web_src/, damit die Desktop-Assets unveraendert bleiben:
Texturen werden dort per Import-Einstellung verkleinert. Danach Export mit dem Preset "Web"
und Aufteilen der .pck in gzip-Teile (Grenze je Datei bei GitHub Pages: 100 MB).
Braucht die Godot-4.7-Exportvorlagen fuer Web.
"""
import argparse
import gzip
import http.server
import json
import functools
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "build" / "web_src"
OUT = ROOT / "build" / "web"
# Nah am Auge (Waffe, Soldaten): hoehere Aufloesung. Boeden/Waende nur fuer die Farbtextur,
# Normal- und Rauheitskarten bleiben klein (sonst waechst der Download um die Haelfte).
HERO = ("assets/weapons/", "assets/characters/soldier", "assets/models/weapons/")
SURFACE_COLOR = re.compile(r"assets/(environment/(\w+/)?)?textures/.*(diff|albedo|color)[^/]*$")
SKIP = {".git", "build", "dist", "captures", "telemetry", "docs"}
PART_BYTES = 48 * 1024 * 1024  # unkomprimiert je Teil


def copy_project():
    SRC.mkdir(parents=True, exist_ok=True)
    for entry in ROOT.iterdir():
        if entry.name in SKIP:
            continue
        dst = SRC / entry.name
        if entry.name == "tools":
            continue
        if entry.is_dir():
            # .godot der Kopie behalten (Import-Cache), sonst spiegeln
            if entry.name == ".godot" and dst.exists():
                continue
            if dst.exists():
                shutil.rmtree(dst)
            shutil.copytree(entry, dst)
        else:
            shutil.copy2(entry, dst)
    (ROOT / "build" / ".gdignore").touch()


def limit_textures(normal, hero):
    changed = 0
    for imp in SRC.joinpath("assets").rglob("*.import"):
        text = imp.read_text(encoding="utf-8")
        if 'importer="texture"' not in text:
            continue
        rel = imp.relative_to(SRC).as_posix()
        limit = hero if rel.startswith(HERO) or SURFACE_COLOR.match(rel) else normal
        new = re.sub(r"process/size_limit=\d+", f"process/size_limit={limit}", text)
        if new != text:
            imp.write_text(new, encoding="utf-8")
            changed += 1
    print(f"[web] {changed} Texturen auf {normal}/{hero} px begrenzt")


def run(cmd, log):
    print("[web]", " ".join(map(str, cmd)))
    with open(log, "w") as fh:
        code = subprocess.run(cmd, stdout=fh, stderr=subprocess.STDOUT).returncode
    if code:
        sys.exit(f"Fehlgeschlagen (Code {code}), siehe {log}")


def split_pck():
    pck = OUT / "index.pck"
    size = pck.stat().st_size
    parts = []
    with open(pck, "rb") as fh:
        while chunk := fh.read(PART_BYTES):
            name = f"pck.{len(parts):03d}.gz"
            (OUT / name).write_bytes(gzip.compress(chunk, 6, mtime=0))
            parts.append(name)
    (OUT / "pck.json").write_text(json.dumps({"size": size, "parts": parts}))
    pck.unlink()
    total = sum((OUT / p).stat().st_size for p in parts)
    print(f"[web] Paket {size / 1e6:.0f} MB -> {len(parts)} Teile, Download {total / 1e6:.0f} MB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", default="godot")
    ap.add_argument("--tex", type=int, default=512)
    ap.add_argument("--tex-hero", type=int, default=1024)
    ap.add_argument("--serve", action="store_true", help="danach auf http://localhost:8060 ausliefern")
    ap.add_argument("--serve-only", action="store_true")
    args = ap.parse_args()
    if not args.serve_only:
        copy_project()
        limit_textures(args.tex, args.tex_hero)
        run([args.godot, "--headless", "--path", SRC, "--import"], ROOT / "build" / "web_import.log")
        shutil.rmtree(OUT, ignore_errors=True)
        OUT.mkdir(parents=True)
        run([args.godot, "--headless", "--path", SRC, "--export-release", "Web", OUT / "index.html"],
            ROOT / "build" / "web_export.log")
        split_pck()
        (OUT / ".nojekyll").touch()
    if args.serve or args.serve_only:
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(OUT))
        print("[web] http://localhost:8060  (Strg+C beendet)")
        http.server.ThreadingHTTPServer(("127.0.0.1", 8060), handler).serve_forever()


if __name__ == "__main__":
    main()
