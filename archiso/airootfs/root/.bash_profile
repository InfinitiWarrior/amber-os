# amber-os live session
# Autologin drops you at a root TTY on tty1.
#
# To reach the graphical installer, run:
#     Hyprland
#
# To make Hyprland launch automatically on login, uncomment the block below.
# Left off by default so a broken graphical stack never traps you at boot.
#
# if [ -z "$WAYLAND_DISPLAY" ] && [ "$XDG_VTNR" = 1 ]; then
#     exec Hyprland
# fi

echo
echo "  amber-os live environment"
echo "  Run 'Hyprland' to start the desktop and installer, or work from this shell."
echo "  Installer command inside Hyprland: calamares  (auto-opens if configured)"
echo
