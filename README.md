# Zenbook speaker audio

System-wide speaker tuning for the ASUS Zenbook S 16 **UM5606WA** on CachyOS or Arch Linux. WirePlumber loads an 18-band LSP parametric EQ and ZaMaximX2 directly into the internal PipeWire sink. There is no extra daemon or virtual output.

## Install

From a current Arch-based desktop session with PipeWire, select the internal Analog Stereo output and unplug headphones for the full speaker test. Run as your regular user from this checkout.

```sh
./install.sh
```

The installer uses sudo for missing packages and system files. It restarts WirePlumber for your session, briefly interrupting audio. Other users pick up the change on their next login. It copies files, so the checkout can move afterward.

Run the same command again to verify an existing installation. The installer upgrades the exact original 15-band policy and removes an identical local override after migration. It stops if other destination files differ or it finds a conflicting local configuration. It removes newly installed config files if verification fails. Packages remain installed.

## Check or remove

```sh
./install.sh --check
./install.sh --uninstall
```

The check plays silence and reads back 216 EQ controls plus three maximizer controls on speakers. With wired headphones plugged in it checks bypass instead. Uninstall removes only matching system files and leaves packages intact.

## What gets installed

- [WirePlumber profile](etc/wireplumber/wireplumber.conf.d/90-zenbook-embedded.conf) under `/etc/wireplumber/wireplumber.conf.d/`
- [Speaker policy and preset](usr/local/share/wireplumber/scripts/zenbook-embedded.lua) under `/usr/local/share/wireplumber/scripts/`

The policy targets `alsa_output.pci-0000_c4_00.6.analog-stereo` and loads the effects only on `analog-output-speaker`. Wired headphones share the device and bypass the effects. Bluetooth, HDMI and USB use separate sinks. The hardware paths are specific to this laptop.

The original 15 Music bands retain Q 4.36. The Earshot A profile adds three stereo bell filters before the maximizer. They boost 115 Hz by 1.5 dB (Q 0.95), cut 1050 Hz by 3 dB (Q 1.0), and boost 8500 Hz by 1.5 dB (Q 0.9). ZaMaximX2 has a 0 dB threshold, 0 dB input gain and 25 ms release. Bass Loudness is omitted. The graph and controls are sent separately to stay within ALSA's 511-byte string limit.

Tested with PipeWire 1.6.12 and WirePlumber 0.5.21. Dependencies include `pipewire`, `pipewire-audio`, `pipewire-pulse`, `wireplumber`, `lsp-plugins-lv2`, `zam-plugins-lv2`, `libpulse` and `python`. Avoid running an additional EasyEffects preset on the same output.
