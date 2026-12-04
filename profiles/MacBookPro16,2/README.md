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
| Touch ID | `t2_sep_transport` + t2touch userspace over the T2 SEP | **lock screen works** (§3); greeter/sudo/polkit stay password |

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

## 3. Touch ID (T2 SEP)

State 2026-12-04: **works for the lock screen** — one fingerprint enrolled, the
Linux-owned identity provisioned once, `omarchy system lock` unlocks with a touch
(PAM stack proven with a direct `pam_authenticate` before relying on it). The
screen after a reboot is still the SDDM greeter: password there, fingerprint from
the first lock on.

Four moving parts, in the order they must be done:
map the SEP (kernel + userspace port) → provision one identity → enroll → wire the
lock screen's PAM. Only the first needs the machine-specific digging; the last is
`touchid/setup.sh` in this profile.

Two of the prerequisites are not files a repo can carry, so each has a
paste-ready prompt for an agent: `touchid/PROMPT-kernel.md` (the T2 kernel on a
fresh install) and `touchid/PROMPT-bridgeos.md` (the T2 firmware, run on macOS).

### 3.1 bridgeOS ≥ 23P6068 (the SEP side)

The AKS create codec and the biometric protocol live in the **T2 firmware**, not
in macOS: `21P4222` (the build this machine came with) rejects create body v4
*and* v5 with SEP status `-13` and creates nothing (a read-only op `0x51` stays
`present=false`), and its BridgeXPC peer advertises protocol v1 only.

What worked: let a macOS installer whose bundled `BridgeVersion.plist` says
`23P6068` or newer run its **first phase**. On T2 Macs the firmware flash happens
there, before the reboot; **the macOS install itself does not have to finish**
and is not needed afterwards.

1. APFS volume on an external disk (a 119 GB SD card was used), installer staged
   by macOS 14.8.9 / build `23J631` (bridgeOS `23P6068`).
2. Boot it — **⌥⌘R** network recovery or the staged installer — pick the external
   volume as destination, let "Preparing…" finish and the machine reboot.
3. Back in Linux: `sudo dmesg | grep 'SEP boot-policy'` must say
   `bridgeOS 24.16.6005.0.0,0 epoch 1.0` (24P6005, what the card ended up on).

Do not use plain **⌘R**: that is the original Catalina recovery, whose bridgeOS
is `17P6610`, *older* than 21P4222 — it cannot move the T2 forward.

Agent prompt for this step: `touchid/PROMPT-bridgeos.md` (runs on macOS; includes
the pre-flight check on the staged `BridgeVersion.plist` that catches the ⌘R case
before anything is written).

### 3.2 Kernel and userspace port (the Linux side)

`touchid/t2touch-port/` in this profile is the whole port, committed so a
reinstall does not have to rediscover it: upstream `macintog/t2touch` @ `5934b05`,
the four local deltas (loader/unloader over `insmod` because `/usr/lib/modules` is
read-only, `python` -> `/usr/bin/python3`, the hash-locked venv), and `fetch.sh`,
which clones, builds `t2_sep_transport.ko`/`applesmc.ko` in an archlinux podman
container against the running T2 kernel's headers, and runs the staging installer.
See that directory's README for prerequisites; §2.1 is the kernel.

```sh
sudo <this profile>/touchid/t2touch-port/fetch.sh
```

Agent prompt for the kernel prerequisite: `touchid/PROMPT-kernel.md` (GRUB entry,
initramfs with `t2bce_*`, the `kernel-default` fallback kept intact).

It stages `/opt/t2-touchid` (daemon, `t2touch`, units), the systemd units, the
D-Bus policy and `/etc/t2-touchid.conf`, which carries this machine's T2 CDC-NCM
peer (`fe80::aede:48ff:fe33:4455` on `enp230s0f1u1`). It never touches
`/var/lib/t2-touchid` (the provisioned identity and its journals).

### 3.3 Provision the identity (once per machine)

The identity is created **in the SEP**, bound to that Linux install; it is not a
file you can copy in. One create attempt per boot, and a rejection still freezes
the journal (fail-closed), so verify before retrying anything.

```sh
# normal boot, transport not yet loaded for this boot
sudo dmesg | grep 'SEP boot-policy'            # bridgeOS build sanity check
cat /sys/module/t2_sep_transport/parameters/identity_create_version  # (after load)
sudo systemctl start t2-sep-transport t2-native-first-run
sudo journalctl -u t2-native-first-run -o cat  # {"state":"mapping-ready"}
```

`/var/lib/t2-touchid/native-provisioning.jsonl` must reach `AKS_MAPPING_ENABLED`.
If a previous boot ended at `AKS_OUTCOME_UNKNOWN`, confirm with the read-only
op `0x51` that nothing was created (`present=false`) before archiving that
journal out of the way — never delete it as the first move.

### 3.4 Enroll

```sh
t2touch enroll        # polkit grant + a few touches, as the desktop user
t2touch status        # ready, 1 fingerprint
t2touch verify        # verify-match (done)
```

This talks to the t2touch `fprintd` facade; `fprintd-enroll` is *not* used (it
runs as root, and the daemon only accepts a claim from the user's own session).

### 3.5 Lock screen PAM

```sh
sudo <this profile>/touchid/setup.sh      # e.g. ~/omageeko-profiles/profiles/MacBookPro16,2/touchid
omarchy system lock                       # Super+Ctrl+L, then touch
```

`setup.sh` is idempotent and self-explaining: it puts `pam_fprintd.so` where PAM
can load it (the host's own module when the distribution package provides it,
otherwise extracted from the Tumbleweed `fprintd-pam` RPM into `/opt/t2-touchid`
and referenced by absolute path), writes `/etc/pam.d/omarchy-lock-fingerprint`,
adds an `fprintd-list` (the lock probe and `omarchy-apply-lock` read that
format), and installs the resume hook + fprintd stop timeout.

### 3.6 What deliberately stays password-only

- **SDDM greeter (`initial login`)**: SDDM 0.21 has no fingerprint API, and the
  daemon only lets the authenticating user's own session claim the reader;
  `sddm-greeter` runs as `sddm` and the bus policy allows only `root` and the
  user. It answers `Access denied` in milliseconds.
- **sudo**: the vendor sudoers sets `Defaults targetpw`, so PAM authenticates as
  `root`; and the desktop user has `NOPASSWD: ALL`.
- **polkit**: polkitd is a root system service with no logind session, so it
  cannot claim the reader.

Re-running `omarchy setup security fingerprint` or `omarchy-apply-lock` removes
the lock stack when only the `/usr/local/bin` shim exists (apply-lock trusts
`/usr/bin/fprintd-list` only): re-run `touchid/setup.sh` afterwards, or install
`fprintd-pam` into the host snapshot to get the distribution module and CLI.

## 4. Manual after an install

- Wi-Fi: `nmcli device wifi connect <SSID>` or the bar menu — one polkit password, then the profile
  is stored.
- Bluetooth: pair from the bar; `bt-agent` (layer 05) is what keeps pairing from looping.
- Nothing else: no dock, no external monitors (until one is used — put its
  rule in `monitors.lua` above). Touch ID is §3: firmware, port, provision,
  enroll (`t2touch enroll`), then `touchid/setup.sh` for the lock screen.

## 5. If a future Omarchy changes the format of these files

`monitors.lua` / `input.lua` are Hyprland's Lua config as Omarchy 4.x reads it: if upstream renames a
field, the layer still copies the file, Hyprland warns and ignores the unknown key. Fix the profile
(the file is the override), rerun layer 04, `hyprctl reload`.
