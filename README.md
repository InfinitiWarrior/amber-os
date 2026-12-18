# AmberOS live ISO

The first UEFI entry starts Hyprland on TTY7 as `amber`. The same account
has an independent Bash login on TTY1 with passwordless sudo. Use the ISO
on a trusted machine or in a VM. The optional installer is for disposable
UEFI VM testing. It never starts automatically.

## Live desktop

Press **Super+F1** (or right-click the logo in the bar) for a searchable list of
every keybind. The main ones:

| Action | Shortcut or control |
|---|---|
| Kitty with Bash or Fish | Super+Enter or Super+Shift+Enter |
| Drop-down terminal | Super+D |
| Application launcher | Super+Space, Super+R or the logo in the bar |
| Alternate launcher or window switcher (Rofi) | Super+Alt+Space or Super+Tab |
| Files or browser | Super+E or Super+B |
| Clipboard history, delete entry, clear | Super+V, Super+Shift+V, Super+Ctrl+V |
| Notification center or do not disturb | Super+N or Super+Shift+N, or the bell |
| Open the latest notification, or dismiss popups | Super+O or Super+Alt+N |
| Screenshot region or screen to clipboard | Print or Shift+Print |
| Screenshot region to file or annotate | Super+Print or Super+Shift+Print |
| Color picker (copies hex) | Super+Shift+C |
| Keyboard layout | Click the keyboard in the bar, or run `amber-keyboard no` |
| Night light | Super+Ctrl+N |
| Hide or show the bar | Super+W |
| Focus | Super with arrow keys or H/J/K/L |
| Move or resize | Super+Shift or Super+Ctrl with arrow keys |
| Workspace or move to workspace | Super+1…0 or Super+Shift+1…0, Super+scroll |
| Previous workspace | Super with the key left of 1 |
| Scratchpad or send to it | Super+S or Super+Shift+S |
| Fullscreen, float, pin or center | Super+F, Super+Shift+Space, Super+Shift+P or Super+C |
| Close window | Super+Q |
| Lock screen (installed system) | Super+Escape |
| Lock, suspend, log out, reboot or power off | Super+Shift+X or the power icon |
| Log out directly | Super+M or Super+Shift+E |

The live profile in `archiso/airootfs/etc/skel/.config` is copied into the
new user's home. Hyprland 0.57 reads `hypr/hyprland.lua`; put personal
additions in `hypr/local.lua`, which it loads last. The separate
`dotfiles/` tree is not installed over it.

The theme follows the AmberOS palette (amber `#FF9A17`, gold `#FFAC37`,
accent `#FFBB6A`, ridge `#DE5E0C` on `#171720`/`#161620`) across Hyprland,
Waybar, Wofi, Rofi, swaync, SwayOSD, Hyprlock, Kitty, GTK 3/4
(adw-gtk3 plus `gtk.css`), Qt (qt5ct/qt6ct), Starship, Fish/Zsh/Bash,
fzf, btop, tmux, git-delta, Neovim and fastfetch. Blur and shadows turn
off inside virtual machines, and animations also turn off when
the AmberOS launcher falls back to Mesa software rendering.

Clipboard history is kept by cliphist and survives closing the source
app (wl-clip-persist). Volume and brightness keys show an on-screen meter.

SwayNC shows notifications from every app and keeps them in a panel grouped
by app. Apps that support it get a reply box, and login codes get a copy
button. Popups pause while the screen is shared or recorded, and wait in the
panel. `amber-alerts` adds system alerts for low battery, nearly full disks,
failed services and a restart needed after a kernel update.

Screen locking and idle locking are disabled in the passwordless live
session; on an installed system Hypridle dims after 4 minutes, locks
after 5, turns the screen off after 6 and suspends after 30. Bluetooth is
deferred. Swaybg displays `archiso/airootfs/usr/share/amber/wallpaper.png` by default.
Right-click an image in Thunar and pick **Set as Wallpaper**, or run
`amber-wallpaper <image>`; the choice is remembered and also used by the lock screen.
Swaybg works on the virtual display where Hyprpaper could not allocate a
graphics buffer.

## Offline installation in a disposable VM

Boot the ISO with x86_64 UEFI, Secure Boot off, private firmware variables
and one **new empty virtual disk** of at least 20 GiB (40 GiB recommended).
Use 6 GiB RAM if possible. Do not attach real disks or host storage. Keep
the ISO mounted. Open **Install AmberOS** via Super+Space. Check the disk
identity before selecting Erase and again before confirming. The only
supported layout is GPT with a FAT32 ESP at `/boot/efi` and an ext4 root
containing `/boot`. No dual boot, encryption, swap or manual layout.

Choose a permanent account distinct from `amber`. The user password is
required for sudo. After successful completion, shut down, disconnect the
ISO and boot the virtual disk. See the [installation target guide](docs/installation-target.md)
for the preparation contract, failure diagnostics and verification.

## Recovery

Use Ctrl+Alt+F1 for the console and Ctrl+Alt+F7 to return to a running
desktop. If your VM intercepts those keys, use its send-key menu.
The UEFI entry **AmberOS live console** adds `amber.text` to skip graphics
for that boot. The same parameter can be appended manually.

`amber-desktop.service` starts once after live user creation. PAM and
logind manage the session. The service drops inherited capabilities with
`setpriv` so GTK can run its sandboxed image loaders. It starts Hyprland
without the upstream launcher's crash retries. Logout or failure switches to TTY1.
On a normal desktop boot, diagnose and retry from there with

```sh
journalctl -b -u amber-desktop.service --no-pager
cat "$XDG_RUNTIME_DIR/amber-desktop.log"
Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua"
sudo systemctl start amber-desktop.service
```

If you selected the console entry, reboot into the desktop entry to retry.

## VMware graphics

Boot **AmberOS live desktop** with UEFI, Secure Boot off and VMware's
**Accelerate 3D graphics** enabled first. Use the same entry for a second
test after powering off the VM and disabling 3D. Neither test needs a disk.

The live desktop and SDDM's standard **Hyprland** session use the same
`amber-graphics` selector. It requires a VMware VM with a single VMware
SVGA PCI display bound to `vmwgfx` and no other DRM card. It waits up to
five seconds for udev and checks EGL as the session user. A successful
GLES check leaves Mesa's default driver in place. If that device cannot
initialize, the launcher tests and selects `kms_swrast` for this session.
An unmatched EGL device leaves Hyprland's normal GBM path in control.
Other display hardware and multi-GPU systems keep their usual settings.

Only the VMware software session prepends a private directory to `PATH`.
Its `kitty` launcher drops the compositor's KMS driver selection and uses
software GL for the terminal. The shell inside Kitty does not inherit
that forced setting. The stock Kitty binary and dotfiles stay in place.

On the live system, inspect the latest startup from TTY1.

```sh
cat "$XDG_RUNTIME_DIR/amber-desktop.log"
journalctl -b -t amber-desktop --no-pager
/usr/lib/amber/amber-desktop --check
```

On an installed system, sign in with your permanent account on TTY3
(Ctrl+Alt+F3) and check SDDM's session log. Both systems support the
standalone probe from a text login outside the desktop environment.

```sh
grep -E 'amber-desktop|amber-egl' ~/.local/share/sddm/wayland-session.log
/usr/lib/amber/graphics/hyprland --check
systemctl status vmtoolsd.service
```

The startup log records the selected card, EGL errors and renderer
when the VMware check runs. Look for an SVGA renderer with acceleration or
`llvmpipe` for software rendering. A passing check covers initialization only.
Confirm the wallpaper, Waybar, Super+Enter and Super+Space work.

If a later renderer failure still occurs, select the desktop entry in
systemd-boot, press **e**, append a space and `amber.vmware=software`,
then press **Enter**. This requests software rendering for that boot only
and still requires the VMware display check. Collect the startup log before
restarting the service or rebooting. For additional diagnostics use

```sh
lspci -nnk | grep -A3 -Ei 'VGA|3D controller|Display controller'
ls -l /dev/dri /dev/dri/by-path
journalctl -b -k -g 'vmwgfx|SVGA|drm' --no-pager
eglinfo -B -a gles
coredumpctl info Hyprland --no-pager
```

On disk, the same one-boot option goes on GRUB's `linux` line (**e**,
then **Ctrl+X** to boot). No live service or automatic login is needed.
VMware guests use the kernel input drivers and libinput. AmberOS limits
vmtoolsd to the KMS resolution plugin and suppresses VMware's clipboard
and drag-and-drop autostart for new accounts. To check resize behavior,
compare `hyprctl monitors` before and after changing the VM window size.
Automatic display resizing under Hyprland still needs VMware validation.

## Build

Use an up-to-date x86_64 Arch Linux host with working Pacman mirrors, an
initialized Arch keyring and network access. Install the build tools once:

```sh
sudo pacman -Syu --needed archiso base-devel dosfstools mtools shadow libglvnd mesa
# Review the recipe, then install its build and runtime dependencies.
makepkg_deps=$(cd repo/pkgbuilds/calamares && makepkg --printsrcinfo |
  awk '$1 == "depends" || $1 == "makedepends" { print $3 }')
sudo pacman -S --needed $makepkg_deps
```

Run the build as a regular user with subordinate UID and GID ranges in
`/etc/subuid` and `/etc/subgid`. Archiso 92 uses unprivileged user namespaces.
Allow about 30 GiB of free space for packages, compilation, staging and output.
The first build downloads the pinned Calamares source, checks both source
hashes and compiles the Qt 6 installer. Use a disposable Arch builder if
you want to keep those build dependencies off your workstation.

```sh
./build.sh
```

The script prints the final path under `out/amber-os-live-vmfix-YYYY.MM.DD-x86_64.iso`.
A successful rebuild on the same UTC date replaces that day's image.
Each build uses a fresh directory under `work/` for the local repository,
Pacman configuration and Archiso staging. Successful builds remove the
Archiso staging area. For paths containing spaces or special characters,
staging uses a private directory in `/var/tmp` so Pacman finds its hooks.
Failed builds leave the staging directory available for diagnosis.
Downloaded packages are reused from `work/cache/` and the host cache.

This is a repeatable build process using rolling Arch repositories. Package
versions and ISO contents can change between builds.

## Test in a VM

With `qemu-desktop` and `edk2-ovmf` installed, boot the newest image from `out/`:

```sh
./vm.sh
```

While the mouse is over the window, every key goes to the VM, so Super shortcuts
act there and not on your own desktop. **Ctrl+Alt+G** switches that by hand. The VM has no
disk and starts fresh each time. Pass an ISO path to boot another image.

## Boot check

Attach the ISO to a new x86_64 VM as its optical drive, use UEFI with Secure
Boot disabled, enable a network adapter and select the first boot entry.
No virtual hard disk is required. Open Kitty and check

```sh
whoami
hyprctl configerrors
systemctl --user is-active pipewire pipewire-pulse wireplumber
wpctl status
notify-send AmberOS "Notifications work"
cat /etc/os-release
findmnt /
nmcli device status
systemctl status pacman-init.service
sudo pacman -Syw --noconfirm tree
```

Pacman key initialization may still be running when the prompt first appears.
Wait for `pacman-init.service` to finish before the download check. The
Pacman command refreshes the live databases and verifies a package download.
Test logout, restart the desktop from TTY1, then use the power menu for
reboot and power off.

On QEMU with OVMF, systemd 262 can report a failed `systemd-loop@` unit
while probing the virtual CD-ROM for partitions. In the Phase 1 boot test,
Archiso mounted the live filesystem successfully and `findmnt /` showed
the writable overlay. Check the journal if the live root fails to mount.
