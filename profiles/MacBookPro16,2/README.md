# MacBookPro16,2 — Apple MacBook Pro 16-inch (2019, T2), bare metal

Picked automatically by `sles/install.sh` when `/sys/class/dmi/id/product_name` is
`MacBookPro16,2`, or with `--profile MacBookPro16,2`.

Omarchy on SLES 16.1 Immutable works on this machine; the profile carries the parts that are this
laptop's own. It exists mostly to record the **prerequisites a profile cannot install** (§2), because
on a T2 Mac those are the whole difference between a working desktop and a dead keyboard.

- `theme` lumon, `terminal` ghostty, `browser` brave.
- `host.packages`: empty on purpose — no installable package adds anything this hardware needs.
- `home/.config/hypr/monitors.lua`: one panel, `eDP-1` "Apple Computer Inc Color LCD",
  2560x1600@60 at scale 1.6 (GDK_SCALE 2), plus a `desc:` example for an external screen.
- `home/.config/hypr/input.lua`: Mac-like trackpad (natural scroll, clickfinger), 3-finger
  workspace carousel.

Verified on the machine on 2026-12-04. Nothing here needs a host snapshot: layer 05 runs with the
empty `host.packages` and only does its machine-independent part (`omageeko-hardware`, `bluez-tools`
→ `bt-agent`, `ipheth-kmp-default`, power-profiles-daemon, BLE privacy timer).

## 1. What works, and what had to be arranged

| Device | Driver / firmware | State |
|---|---|---|
| Wi-Fi (BCM4364/4) | `brcmfmac` + `brcmfmac4364b3-pcie.apple,*` blobs | works (firmware files are **not** in any SLES package, see §2.4) |
| Bluetooth (BCM4377) | `hci_bcm4377` | present in SLES's kernel too |
| Keyboard, trackpad, Touch Bar, audio | `apple-bce` → `t2bce_vhci`, `t2bce_core`, `t2bce_dma`, `hid_appletb_kbd`, `hid_appletb_bl`, `t2bce_audio` | **only in a T2-patched kernel** (§2.1) |
| Temperature/fans | `applesmc` | mainline, works |
| Touch ID | not supported on Linux | no `fprintd` here, and no fingerprint branch |

## 2. Prerequisites (a profile cannot carry these)

### 2.1 Kernel: a T2-patched one

This machine runs `7.2.15-arch1-1-t2` (Arch's `linux-t2`), installed by hand and owned by no package:
`/lib/modules/7.3.6-2-default` (SLES, also installed) has `hci_bcm4377` but **no `t2bce_*` and no
`hid_appletb_*`**, i.e. no internal keyboard, trackpad, Touch Bar or speakers. Consequences to know
before touching the kernel:

- `sdbootutil`/`dracut` boot entries were arranged around the T2 kernel; a `transactional-update`
  that pulls a new `kernel-default` does not remove it, but check the boot entry after an update.
- The T2 kernel's modules are not RPM-owned, so nothing rebuilds an out-of-tree module against it.

### 2.2 `/etc/dracut.conf.d/99-t2.conf` — T2 input in the initramfs

```ini
# Apple T2 keyboard/trackpad must be available in the initramfs for LUKS
# prompts and for very early boot. Harmless if a module is not present.
add_drivers+=" t2bce_vhci t2bce_core t2bce_dma usbhid hid_apple hid_generic xhci_pci xhci_hcd "
```

Without it the LUKS prompt never receives a keystroke. Rebuild: `sudo dracut -f`.

### 2.3 `/etc/modprobe.d/brcmfmac.conf` — the Wi-Fi password that "is not accepted"

```ini
# Broadcom's firmware supplicant and authenticator fail the WPA four-way
# handshake on Apple hardware, which surfaces as a rejected password.
# Disable both so wpa_supplicant performs the handshake instead.
options brcmfmac feature_disable=0x82000
```

Symptom without it: `nmcli`/the bar retries the passphrase and the AP logs a 4-way handshake
failure. Reboot (or `modprobe -r brcmfmac && modprobe brcmfmac`) after changing it.

### 2.4 Broadcom firmware blobs

`/usr/lib/firmware/brcm/brcmfmac4364b3-pcie.apple,*` (`.bin`, `.clm_blob`, `.txcap_blob`,
`-HRPN-*` files) are **not owned by any SLES package** — they were installed by hand. Back them up
before a reinstall; `kernel-firmware-all` does not provide them.

### 2.5 polkit: the "password is not accepted" prompt

Not this machine's problem only: SLES's polkit ships an empty admin group list, so prompts asked for
**root**'s password, which is locked — adding a Wi-Fi network from the bar could never succeed. Fixed
by layer 00 of omageeko-immutable (≥ `3dec26d`); if it reappears, read
[`sles/hosts/README.md`](https://github.com/nunix/omageeko-immutable/blob/main/sles/hosts/README.md)
and check `journalctl -b -u polkit` for `for [root]`.

## 3. Manual after an install

- Wi-Fi: `nmcli device wifi connect <SSID>` or the bar menu — one polkit password, then the profile
  is stored.
- Bluetooth: pair from the bar; `bt-agent` (layer 05) is what keeps pairing from looping.
- Nothing else: no fingerprint enrolment, no dock, no external monitors (until one is used — put its
  rule in `monitors.lua` above).

## 4. If a future Omarchy changes the format of these files

`monitors.lua` / `input.lua` are Hyprland's Lua config as Omarchy 4.x reads it: if upstream renames a
field, the layer still copies the file, Hyprland warns and ignores the unknown key. Fix the profile
(the file is the override), rerun layer 04, `hyprctl reload`.
