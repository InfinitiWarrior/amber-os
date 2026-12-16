#!/usr/bin/env bash
# Build the selected recipes into a new, isolated Pacman repository.
set -euo pipefail
recipes="$(cd -- "$(dirname -- "$0")" && pwd -P)/pkgbuilds"
out=${1:?Usage: build-repo.sh NEW_DIRECTORY PACKAGE...}
shift
(( $# && EUID != 0 )) || { echo "Specify package names and run as a regular user." >&2; exit 1; }
mkdir -- "$out"
out=$(realpath -- "$out")
for name in "$@"; do
    if [[ ! $name =~ ^[a-z0-9][a-z0-9+_.-]*$ || ! -f $recipes/$name/PKGBUILD ]]; then
        echo "Missing or invalid Amber recipe: $name" >&2
        exit 1
    fi
    (
        cd "$recipes/$name" || exit 1
        export PKGDEST="$out" BUILDDIR="$out/build" PKGEXT=.pkg.tar.zst
        # makepkg checks dependencies and source integrity before packaging.
        makepkg --clean --noconfirm
    ) || { echo "Could not build $name. Check makepkg's dependencies and errors above." >&2; exit 1; }
done
cd "$out"
repo-add amber.db.tar.gz ./*.pkg.tar.zst
