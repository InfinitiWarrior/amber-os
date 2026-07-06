#!/usr/bin/env bash
set -euo pipefail
U=amber
if ! id "$U" &>/dev/null; then
  useradd -m -G wheel,network,video,audio,storage,optical,power -s /bin/bash "$U"
  echo "${U}:amber" | chpasswd
fi
install -d -o "$U" -g "$U" -m 700 "/home/$U/.config"
install -d -o "$U" -g "$U" -m 755 "/home/$U/.config/hypr"
install -m 644 -o "$U" -g "$U" /etc/amber/hyprland-live.conf "/home/$U/.config/hypr/hyprland.conf"
cat > "/home/$U/.bash_profile" <<'PROF'
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "${XDG_VTNR:-}" = "1" ]; then
  exec Hyprland
fi
PROF
chown "$U:$U" "/home/$U/.bash_profile"
