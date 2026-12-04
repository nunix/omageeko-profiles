# Prompt for an agent: raise the T2 firmware (bridgeOS) on a MacBookPro16,2

Paste this whole file into the agent's first message. It is written for an agent
(or a person at the keyboard) with a **terminal on macOS** — an installed macOS,
or the installer's `Utilities ▸ Terminal`. The Linux side is only used to verify
before and after. No second Mac is available.

---

## Task: get bridgeOS ≥ 23P6068 onto this machine's T2, without touching the internal Linux disk

### Why (the Linux side cannot do this)

The T2 SEP holds the AppleKeyStore create codec and the biometric BridgeXPC
protocol. This machine shipped with **bridgeOS `21P4222`**, which:

- rejects AKS identity-create bodies **v4 and v5** with SEP status `-13` (the
  mailbox dispatcher's "codec rejected the body before execution"), and creates
  nothing — a read-only op `0x51` still reports `present=false`, and
- advertises BridgeXPC `MaxSupportedProtocolVersion: 1`, while the Linux Touch ID
  stack needs the v2-gated commands.

So Linux-side Touch ID cannot complete on this firmware. The fix is the firmware
itself: `t2touch` upstream lists 23P6068 as a v5 build, and Apple currently signs
`24P6005` (bridgeOS 11.0) for `iBridge2,16`. **Target: ≥ 23P6068.**

On T2 Macs the firmware is flashed by the macOS installer/updater — there is no
Linux path, no separate download, and no Apple tool that runs on Linux.

### What the working procedure looked like (2026-12-04)

An external **119 GB SD card**, partitioned APFS, with a **macOS 14.8.9 (build
23J631)** installer staged on it (its bundled bridgeOS is `23P6068`). The
installer was booted, told to install to the **card**, and its first phase was
allowed to run. The card afterwards held only
`macOS Install Data/` — **the macOS install never finished, and that is fine**:
the T2 flash happens in that first phase, before the reboot. Result:

```
dmesg (Linux, next boot): received T2 SEP boot-policy response 1 for
                          bridgeOS 24.16.6005.0.0,0 epoch 1.0
```

Note `24P6005` is newer than the `23P6068` the installer carried — the flash does
not necessarily reproduce the installer's bundled build (observed 2026-12-04).
Do not treat that as an error; the test is `>= 23P6068`.

### The trap that wasted a whole attempt

**⌘R is the *original* recovery** (Catalina 10.15.7, bridgeOS `17P6610`), which is
*older* than `21P4222` — it can flash nothing forward. Use **⌥⌘R** (internet
recovery) or an installer already staged on external media. Pre-flight check,
before letting anything reboot: read the staged

```
<external volume>/macOS Install Data/Locked Files/Boot Files/BridgeVersion.plist
```

`BridgeProductBuildVersion` must be **≥ 23P6068** (e.g. `23P6068`). If it is
`17P6610`, the wrong installer is running — abort, do not install.

### Hard safety rules

1. **Never select, erase, repartition or "First Aid" the internal
   `APPLE SSD AP0512N` (`disk0` / `nvme0n1`).** It is the Linux system, not
   something to repair. If the external volume is not offered as a destination,
   stop and report — do not "make space" on the internal disk.
2. The firmware write happens early; **do not cut power, do not close the lid,
   do not force-restart** while the Apple logo / progress bar is up. The machine
   may reboot more than once on its own.
3. A failed OTA can leave the T2 needing a **DFU revive from another Mac** (Apple
   Configurator). There is no second Mac here. If the installer reports a
   firmware error, **stop and report**; do not retry in a loop.
4. Nothing needs to be preserved on the external card. It can be erased
   afterwards; macOS does not need to be usable.
5. Wi-Fi is required only for internet recovery; a staged installer works
   offline.

### Steps

1. **Record the current state** (on macOS, or from Linux before starting):

   ```sh
   system_profiler SPiBridgeDataType -json          # macOS: build + version
   # Linux: sudo dmesg | grep 'SEP boot-policy'
   ```

   Expected before: `21P4222` / `21.16.4222.0.0,0`. If it is already ≥ 23P6068,
   stop — nothing to do.

2. **Confirm the installer's payload** — an installer whose staged
   `BridgeVersion.plist` says ≥ 23P6068. On a booted macOS, the newest available
   macOS for this model is fine (`sudo softwareupdate --list --all` or the App
   Store); in recovery, use **⌥⌘R**, never ⌘R.

3. **Stage to the external volume only.** Disk Utility: erase the *card* as APFS
   / GUID if needed; select it as the install destination. The internal disk must
   stay untouched and unselected.

4. **Let the first phase run.** The installer stages
   `macOS Install Data/` on the external volume and flashes the T2, then reboots.
   Subsequent reboots may land in GRUB/Linux instead of the macOS installer —
   that is expected and harmless; do **not** chase the install.

5. **Verify from Linux:**

   ```sh
   sudo dmesg | grep 'SEP boot-policy'
   # want: received T2 SEP boot-policy response 1 for bridgeOS 24.16.6005.0.0,0 epoch 1.0
   # only if the t2touch port is already installed (profile README §3.2):
   #   source /etc/t2-touchid.conf
   #   /opt/t2-touchid/.venv/bin/python /opt/t2-touchid/src/bridge-xpc-probe.py \
   #     --host "$T2_TOUCHID_HOST" --interface "$T2_TOUCHID_INTERFACE" \
   #     --port "$(cat /var/lib/t2-touchid/biometric-port)"
   # want: OSBuild 24P6005, BridgeXPCVersion 39
   ```

   The definitive functional check is the Linux identity create (profile README
   §3.3): it returns `-13` on 21P4222 and succeeds once the firmware is new
   enough.

6. **Report** the new build, and say whether the macOS install completed (it
   almost certainly did not, and need not).

### If it fails

Collect, from macOS:

```sh
system_profiler SPiBridgeDataType -json > t2-report/spibridge.json
log show --last 6h --predicate 'process == "softwareupdated"' 2>/dev/null \
  | grep -iE 'bridge|firmware|24P|23P' > t2-report/softwareupdated.log
tail -500 /var/log/install.log > t2-report/install.log
```

and from the external volume, `macOS Install Data/Locked Files/Boot Files/BridgeVersion.plist`
plus the first 200 lines of `macOS Install Data/InstallInfo.plist`. Then stop:
a half-written T2 needs a DFU revive, which needs a second Mac — do not improvise.

### What this does not do

It does not install macOS (unnecessary), does not touch Linux, and does not
enroll Touch ID. After it, the Linux work continues at profile README §3.2
(port, provision, enroll).
