#!/usr/bin/env bash
# Veroeffentlicht build/web auf GitHub Pages (Branch gh-pages, immer nur ein Commit,
# damit das Repo nicht mit jedem Build waechst). Vorher: python3 tools/build_web.py
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$root/build/web/pck.json" ] || { echo "Erst bauen: python3 tools/build_web.py" >&2; exit 1; }
url="$(git -C "$root" remote get-url origin)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp -r "$root/build/web/." "$tmp/"
git -C "$tmp" init -q -b gh-pages
git -C "$tmp" config user.name "$(git -C "$root" config user.name || echo build)"
git -C "$tmp" config user.email "$(git -C "$root" config user.email || echo build@localhost)"
git -C "$tmp" add -A
git -C "$tmp" commit -qm "Web-Build $(git -C "$root" rev-parse --short HEAD)"
git -C "$tmp" push --force "$url" gh-pages
