#!/usr/bin/env bash
# Build every PKGBUILD under pkgbuilds/ and assemble the [amber] repo.
# Run on your Arch machine (needs makepkg + official repos), NOT as root.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$REPO_ROOT/x86_64"
DB="amber"

mkdir -p "$OUT"

for d in "$REPO_ROOT"/pkgbuilds/*/; do
  name="$(basename "$d")"
  [ "$name" = "_template" ] && continue
  [ -f "$d/PKGBUILD" ] || continue
  echo ">>> building $name"
  ( cd "$d" && makepkg -Cf --skippgpcheck --noconfirm )
  cp "$d"/*.pkg.tar.zst "$OUT"/ 2>/dev/null || { echo "!! $name produced no package"; }
done

echo ">>> updating repo db"
cd "$OUT"
rm -f "$DB".db* "$DB".files*
repo-add "$DB.db.tar.gz" ./*.pkg.tar.zst

echo
echo "Done. Repo at: $OUT"
echo "Packages:"; ls -1 "$OUT"/*.pkg.tar.zst 2>/dev/null || echo "  (none)"
echo
echo "Add to archiso/pacman.conf (absolute path):"
echo "  [amber]"
echo "  SigLevel = Optional TrustAll"
echo "  Server = file://$OUT"
