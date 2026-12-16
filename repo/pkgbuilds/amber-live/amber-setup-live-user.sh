#!/usr/bin/env bash
set -euo pipefail
U=amber
if ! id "$U" &>/dev/null; then
  useradd -m -G wheel,network,video,audio,storage,optical,power -s /bin/bash "$U"
fi
