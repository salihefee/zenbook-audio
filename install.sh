#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
export LC_ALL=C
die() { echo "$*" >&2; exit 1; }
(( EUID != 0 )) || die "Run as your desktop user. The script calls sudo when needed."
action=${1:-install}
case "$action" in
  install|--check|--uninstall) ;;
  *) die "Usage: ./install.sh [--check|--uninstall]" ;;
esac
files=(usr/local/share/wireplumber/scripts/zenbook-embedded.lua
       etc/wireplumber/wireplumber.conf.d/90-zenbook-embedded.conf)
present=0
for path in "${files[@]}"; do
  [[ -f "$path" ]] || die "Missing repository file: $path"
  if [[ -e /$path || -L /$path ]]; then
    [[ -f /$path && ! -L /$path ]] && cmp -s "$path" "/$path" ||
      die "Preserving modified file /$path. Review it before continuing."
    present=$((present+1))
  fi
done
if [[ $action == --uninstall ]]; then
  (( present )) || { echo "Already removed."; exit 0; }
  sudo rm -f -- "/${files[1]}" "/${files[0]}"
  systemctl --user restart wireplumber
  echo "Removed speaker processing. Packages left installed."
  exit 0
fi
grep -q 'UM5606WA' /sys/class/dmi/id/product_name ||
  die "This preset targets the Zenbook S 16 UM5606WA."
command -v pacman >/dev/null || die "Requires Arch Linux or CachyOS."
for item in "${files[@]}"; do
  case $item in
    etc/*) override="${XDG_CONFIG_HOME:-$HOME/.config}/${item#etc/}" ;;
    *) override="${XDG_DATA_HOME:-$HOME/.local/share}/${item#usr/local/share/}" ;;
  esac
  [[ ! -e $override ]] || die "Local override found: $override"
done
missing=()
for pkg in pipewire pipewire-audio pipewire-pulse wireplumber lsp-plugins-lv2 zam-plugins-lv2 libpulse python; do
  pacman -Q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
done
if (( ${#missing[@]} )); then
  [[ $action == install ]] || die "Missing packages: ${missing[*]}"
  sudo pacman -S --needed "${missing[@]}"
fi
if [[ $action == install ]]; then
  systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber.service
fi
sink=alsa_output.pci-0000_c4_00.6.analog-stereo
ready() {
  for _ in {1..20}; do
    if pactl list short sinks | awk -v s="$sink" '$2==s {found=1} END {exit !found}'; then return 0; fi
    sleep .25
  done
  return 1
}
ready || die "Internal stereo sink missing. Select Analog Stereo and retry."
if pactl list short sinks | grep -w music_eq_input >/dev/null; then
  die "Disable the old Music EQ virtual sink first to prevent double processing."
fi
if (( present == 2 )); then
  python3 verify.py
  exit 0
fi
[[ $action == install ]] || die "System-wide files are missing."
sudo -v
created=()
rollback() {
  trap - EXIT
  set +e
  for path in "${created[@]}"; do
    if cmp -s "$path" "/$path"; then sudo rm -- "/$path"; fi
  done
  systemctl --user restart wireplumber
  echo "Install failed. Rolled back newly installed configuration." >&2
}
trap rollback EXIT
for path in "${files[@]}"; do
  [[ ! -e /$path ]] || continue
  sudo install -D -o root -g root -m 0644 "$path" "/$path"
  created+=("$path")
done
systemctl --user restart wireplumber
ready || die "Internal sink did not return."
sleep .5
python3 verify.py
trap - EXIT
echo "Installed for all users. Other active sessions pick it up on next login."
