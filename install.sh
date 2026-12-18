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
upgrade=0
local_policy="${XDG_DATA_HOME:-$HOME/.local/share}/wireplumber/scripts/zenbook-embedded.lua"
original=f8b6670827be79c5ebc3b47882ce84184a25b38fc6bddd3d4ea484ff2011670d
earshot_a=e719bdf66eaae823c6e0500432cfbad6ed22a1a0d45237361fb6486637a79977
smooth=830b1a15a6071b6d7ed9a35fdfdb84cda97f49751886fab1692a73fa842678b9
has_local=0
if [[ -f $local_policy && ! -L $local_policy ]] && cmp -s "$local_policy" "${files[0]}"; then
  has_local=1
fi
for path in "${files[@]}"; do
  [[ -f "$path" ]] || die "Missing repository file: $path"
  if [[ -e /$path || -L /$path ]]; then
    if [[ $path == "${files[0]}" && -f /$path && ! -L /$path ]] &&
       checksum=$(sha256sum "/$path" | cut -d' ' -f1); then
      if [[ $checksum == "$original" || $checksum == "$earshot_a" || $checksum == "$smooth" ]]; then
        upgrade=1
        continue
      fi
    fi
    [[ -f /$path && ! -L /$path ]] && cmp -s "$path" "/$path" ||
      die "Preserving modified file /$path. Review it before continuing."
    present=$((present+1))
  fi
done
if [[ $action == --uninstall ]]; then
  (( present || upgrade )) || { echo "Already removed."; exit 0; }
  sudo rm -f -- "/${files[1]}" "/${files[0]}"
  if (( has_local )); then rm -- "$local_policy"; fi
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
  if (( has_local )) && [[ $override == "$local_policy" ]]; then continue; fi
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
if (( upgrade && has_local && present == 1 )) && [[ $action == --check ]]; then
  python3 verify.py
  echo "Personal tuning active locally. Run ./install.sh to upgrade all users."
  exit 0
fi
if (( present == 2 )); then
  python3 verify.py
  exit 0
fi
[[ $action == install ]] || die "System-wide files are missing."
sudo -v
created=()
backup=$(mktemp)
if (( upgrade )); then cp "/${files[0]}" "$backup"; fi
rollback() {
  trap - EXIT
  set +e
  for path in "${created[@]}"; do
    if cmp -s "$path" "/$path"; then sudo rm -- "/$path"; fi
  done
  if (( upgrade )); then sudo install -m 0644 -o root -g root "$backup" "/${files[0]}"; fi
  if (( has_local )); then install -Dm644 "${files[0]}" "$local_policy"; fi
  rm -f -- "$backup"
  systemctl --user restart wireplumber
  echo "Install failed. Rolled back newly installed configuration." >&2
}
trap rollback EXIT
if (( upgrade )); then
  sudo install -m 0644 -o root -g root "${files[0]}" "/${files[0]}"
  cmp "${files[0]}" "/${files[0]}"
fi
for path in "${files[@]}"; do
  [[ ! -e /$path ]] || continue
  sudo install -D -o root -g root -m 0644 "$path" "/$path"
  created+=("$path")
done
if (( has_local )); then rm -- "$local_policy"; fi
if (( !has_local || present != 1 )); then systemctl --user restart wireplumber; fi
ready || die "Internal sink did not return."
sleep .5
python3 verify.py
trap - EXIT
rm -f -- "$backup"
echo "Installed for all users. Other active sessions pick it up on next login."
