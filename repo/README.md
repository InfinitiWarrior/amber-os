# AmberOS build repository

The root `./build.sh` reads [the local package list](../archiso/packages.x86_64.amber)
and passes the same names to `repo/build-repo.sh` and `mkarchiso`. Only
`amber-live` is needed for Phase 1. It supplies the live account service and
TTY1 autologin. The Archiso profile enables the service.

Each entry must match a directory under `repo/pkgbuilds/` and the Pacman
package name. Use one name per line. Comments and blank lines are ignored.
The other recipes and the separate meta-packages are not built automatically.

The builder runs makepkg as the invoking user. If it reports missing build
dependencies, install them on the build host and rerun the build. Keep the
checksums in the PKGBUILD in sync with its sources.

For a package-only check from the checkout root, specify a new output directory:

```sh
mkdir -p work
./repo/build-repo.sh work/test-repo amber-live
```

The generated database and packages are local build inputs. The build-specific
Pacman configuration allows unsigned packages only for this local repository.
The host's Pacman configuration is untouched, and the checkout URL is not
added to the live system.
