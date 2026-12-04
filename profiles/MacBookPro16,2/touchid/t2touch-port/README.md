# t2touch port for MacBookPro16,2

Upstream [macintog/t2touch](https://github.com/macintog/t2touch) is the project that
makes the T2 SEP usable from Linux (AppleKeyStore identity, biometric BridgeXPC,
the `fprintd` facade Omarchy's lock screen talks to). It is written for Arch: its
installer uses `pacman`, `dkms` and `mkinitcpio`, replaces `applesmc` on disk, and
expects a writable `/usr`.

This machine is openSUSE (transactional, read-only `/usr`, no pacman), so the port
stages upstream's file layout instead, with four local deltas and a container
build. Everything here was used to bring this machine up on 2026-12-04 and is
committed so a reinstall does not have to rediscover it.

## What is here

| File | What it is |
|---|---|
| `fetch.sh` | clone upstream at the pin, apply the delta, build the modules in podman, run the installer. `--stage-only` stops after the checkout (no root, no build). |
| `install.sh` | the port's staging installer (upstream's `install.sh`, adapted; idempotent, never removes identity state) |
| `overlay/omageeko-t2-sep-transport-load.sh` | the transport loader the unit runs: `insmod` from `/var/lib/omageeko/t2/modules` (no writable `/usr/lib/modules`, so no `modprobe`), module arguments and the one-shot identity gates |
| `overlay/omageeko-t2-sep-transport-unload.sh` | `rmmod` only; a SEP-registered module refuses to leave silently |
| `overlay/src/t2-bridge-network-prepare.patch` | upstream runs `python`; this host has `python3` only |
| `req-nolzfse.txt` | hash-locked venv (pymobiledevice3 + dbus-next) with the cp313 pin for `lzfse`, which upstream's hashed list only carries for cp314 |

The rest of what `install.sh` installs (units, polkit action, `t2-touchid.conf.example`,
the `t2touch` CLI, the workers, the applesmc packaging) is upstream's, unmodified.

## Prerequisites

1. **A T2-patched kernel** (§2.1 of the profile README; if a reinstall lost it,
   `../PROMPT-kernel.md` is a paste-ready task for an agent). The modules are built
   against the *running* kernel: `uname -r` must end in `-t2`, and
   `/var/lib/omageeko/t2/kbuild/<uname -r>/` must hold that kernel's headers
   (`linux-t2-headers` from `pkgs.omarchy.org`). Without the T2 modules there is
   no internal keyboard, so this is not optional.
2. **bridgeOS ≥ 23P6068** on the SEP (§3.1 of the profile README;
   `../PROMPT-bridgeos.md` for the macOS-side procedure). With 21P4222
   the identity create is rejected with SEP status `-13`, which the port records
   as `AKS_OUTCOME_UNKNOWN` and refuses to retry.
3. `podman` and network access for the Arch build container and the venv.
4. Writable `/var/lib/omageeko` (it is a `/var` path, outside the root snapshots).

## Usage

```sh
sudo touchid/t2touch-port/fetch.sh          # stage + build + install
# or, to only produce the checkout (e.g. to read the code):
T2DIR=/tmp/t2test touchid/t2touch-port/fetch.sh --stage-only
```

`fetch.sh` is idempotent: it reuses an existing checkout, re-applies the delta only
when it is missing, rebuilds the modules, and re-runs the installer, which keeps
`/var/lib/t2-touchid` (the provisioned identity, keybag, journals) untouched.

Then reboot and follow §3.3–§3.5 of the profile README (provision once, enroll,
`touchid/setup.sh`, lock the screen).

## What the installer writes, and why it is safe to re-run

- `/opt/t2-touchid` (daemon, sources, venv), `/usr/local/sbin` helpers,
  `/usr/local/bin/t2touch`, the polkit action.
- `/etc/systemd/system/*.service` (transport, biometric ready, fprintd facade,
  first-run, …), `/etc/dbus-1/system.d/99-t2-touchid-fprint.conf` (only `root` and
  the desktop user may talk to `net.reactivated.Fprint`),
  `/etc/modprobe.d/t2-sep-boot-state.conf`, `/etc/t2-touchid.conf` (0600),
  an encrypted system credential for the compatibility path.
- `omageeko-t2-applesmc.service` loads the patched `applesmc.ko` with
  `t2_sep_boot_state=1`, which is how the kernel publishes `bridgeOS <build>`
  (that line is the firmware check in §3.1).

It does **not** touch `/var/lib/t2-touchid`, does not create or delete an
identity, and does not enable `identity_provisioning` — that gate is opened per
boot by `t2-sep-transport-load` only while first-run state is incomplete.
