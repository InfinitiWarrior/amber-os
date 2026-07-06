# amber repo

Your own pacman repository. PKGBUILDs here clone tools from upstream git,
build them, and get bundled into a `[amber]` repo that the ISO installs from.
No AUR, no BlackArch.

## Add a tool
1. `cp -r pkgbuilds/_template pkgbuilds/amber-yourtool`
2. Edit the PKGBUILD (set url, source git+https, build(), package()).
3. `./build-repo.sh`
4. Add the tool's `provides` name (e.g. `yourtool`) to
   `../archiso/packages.x86_64.amber`.

## Wire into the build (once)
`build-repo.sh` prints the exact block. Append to `../archiso/pacman.conf`:

    [amber]
    SigLevel = Optional TrustAll
    Server = file:///ABSOLUTE/PATH/TO/amber-os/repo/x86_64

Then list your `[amber]` packages in `packages.x86_64` (or keep them in
`packages.x86_64.amber` and `cat` them together before building).

## Why file:// TrustAll
Local unsigned packages. Fine for personal builds. Sign the db later if you
distribute the ISO publicly.
