# omageeko profiles

Per-machine profiles for [omageeko-immutable](https://github.com/nunix/omageeko-immutable) —
Omarchy's Hyprland desktop on **SLES 16.1 Immutable**.

Omageeko installs the same OS, desktop, session and Omarchy tree on every machine. A *host profile*
is the only machine-specific input of a run: the monitor layout, the input and key overrides, the
three one-word preferences (theme, terminal, browser) and the host packages that machine's hardware
needs. This repo is where those live when they outgrow the checkout — several machines, or machines
that belong to someone else.

Nothing here is an installer: a profile is data, read by `sles/install.sh` and layers 04/05 of
omageeko-immutable. The one exception is `profiles/MacBookPro16,2/touchid/setup.sh`, the Touch ID
host integration that machine needs and no package supplies; it is idempotent and self-explaining,
and only that profile runs it.

---

## 1. The model in one screen

| | Identical everywhere | Per machine (a profile) |
|---|---|---|
| What | base packages, SDDM, fonts, Omarchy tree, Hyprland/Quickshell version, session, RPMs | `~/.config/hypr/monitors.lua`, `~/.config/hypr/input.lua`, `bindings.lua`, `omarchy/shell.json`, `theme`, `terminal`, `browser`, `host.packages` |
| Applied by | layers 00-03 (never read the profile) | layer 04 (`home/`, the three words), layer 05 (`host.packages`, system snapshot) |
| Risk if wrong | none: it is the same install | it is confidently wrong: a monitor rule or a kernel module for hardware that isn't there |

Rule of thumb: **a profile never changes the OS, only what that machine looks like and which
packages its own chips need.** If a change is not about one machine's hardware or layout, it belongs
in omageeko-immutable, not here.

---

## 2. How omageeko finds a profile

```
--profile <name>            (explicit, wins)
  > $OMAGEEKO_HOST_PROFILE  (exported by the caller)
  > /sys/class/dmi/id/product_name   (the machine names itself: MacBookPro16,2, 21K6S0A00C, …)
  > kvm-guest                (generic fallback)
```

Names are looked up in `$OMAGEEKO_HOSTS_DIR` first, then in the checkout's `sles/hosts/`. The
built-in directory stays on the path on purpose: `kvm-guest` and the reference profiles live there,
so an external repo only has to hold the profiles it actually adds.

```
OMAGEEKO_HOSTS_DIR=~/omageeko-profiles/profiles sles/install.sh
```

The variable is inherited by `sles/install.sh` and written into the resume unit it arms
(`omageeko-sles-resume.service`), so a run that continues after its reboot still finds the profile.

Compatibility: `OMAGEEKO_HOSTS_DIR` needs omageeko-immutable **≥ d39233e**. On anything older, copy
the profile into the checkout instead:
`cp -a profiles/MacBookPro16,2 ~/omageeko-immutable/sles/hosts/`.

---

## 3. Quick start

On the machine being installed, with the checkout at `~/omageeko-immutable`:

```bash
git clone https://github.com/nunix/omageeko-profiles.git ~/omageeko-profiles

# what would the run pick? (preflight only, changes nothing)
OMAGEEKO_HOSTS_DIR=~/omageeko-profiles/profiles \
  ~/omageeko-immutable/sles/install.sh --dry-run

# the install itself, existing profile picked by DMI product name
OMAGEEKO_HOSTS_DIR=~/omageeko-profiles/profiles \
  ~/omageeko-immutable/sles/install.sh --unattended
```

Through the fetch-and-install bootstrap (no git needed on the target), the variable goes before the
command:

```bash
OMAGEEKO_HOSTS_DIR=/var/home/user/omageeko-profiles/profiles \
  bash /tmp/omageeko-bootstrap.sh --profile MacBookPro16,2
```

Re-applying a profile to a machine that is already installed is a normal layer rerun (idempotent,
differing files get a `<file>.bak.<epoch>` next to them):

```bash
OMAGEEKO_HOSTS_DIR=~/omageeko-profiles/profiles \
  ~/omageeko-immutable/sles/layers/04-session/install.sh --phase user
```

---

## 4. Layout

```
README.md                     this file
check.sh                      structure check for every profile in profiles/
profiles/
  _template/                  a skeleton to copy; not installed anywhere
  MacBookPro16,2/             a real profile (Apple T2 MacBook, the T2 kernel prerequisite included)
    touchid/                  its Touch ID: setup.sh (lock-screen PAM) and t2touch-port/ (the SEP port itself)
```

Each profile directory has the same shape as the ones in omageeko-immutable's `sles/hosts/`:

```
<name>/                       the name omageeko resolves: the DMI product name, or whatever --profile says
  README.md                   humans and agents: what this machine is, what the profile assumes, what is manual
  theme                       one word: the Omarchy theme (applied by omarchy-theme-set)
  terminal                    one word: alacritty | foot | ghostty | kitty
  browser                     one word: chromium | brave
  host.packages               one RPM name per line, # comments; layer 05, one root snapshot
  home/.config/...            files copied into $HOME with `install`
  home/.local/...             (same; executables keep +x)
```

---

## 5. Anatomy, file by file

**`theme`, `terminal`, `browser`** — a single token, read with `tr -d '[:space:]'`, so a trailing
comment would become part of the value and the layer would abort with `Unknown terminal in …`. Keep
them one word on one line. All three are optional: omit the file, keep the Omarchy default.
`terminal` must be a terminal the layer's `case` knows, and it must be installed (Ghostty comes from
layer 03). `browser` is Omarchy's name (`brave` → `brave-browser.desktop`).

**`host.packages`** — host RPMs whose need comes from *that* machine's hardware, installed by layer
05 in the same transaction as the rest of the layer: `kernel-default-extra` because a chip needs
out-of-tree modules, `fprintd`+`libfprint` for a fingerprint reader, `sof-firmware` for a DSP,
`ddcutil` for external-monitor brightness. Two consequences worth knowing:

- a machine with `fprintd-pam` here and SDDM as display manager gets the fingerprint branch
  (`/etc/pam.d/sddm` replaced, `omageeko-greeter-fingerprint.service` enabled);
- `host.packages` is empty more often than not. The T2 example in this repo has **no** packages: its
  hardware support is the kernel, which no profile can install (see §7).

**`home/`** — copied into `$HOME` by layer 04, file by file: identical files are skipped, differing
targets are first saved as `<file>.bak.<epoch>`, executables keep their mode. Only paths under
`.config/` and `.local/` are expected. Keep the *overrides* here, not whole dotfile trees — Omarchy
owns the rest and updates it.

**`README.md`** — the part that makes a profile reviewable: which machine (DMI name), what each
machine-specific line in `monitors.lua` means, what the profile assumes about the hardware, and what
stays manual (enrol the fingerprint, pair the mouse, install a kernel). `check.sh` warns when a
profile has no README.

---

## 6. Adding a profile for a machine

```bash
cat /sys/class/dmi/id/product_name          # the name omageeko will use, e.g. MacBookPro16,2
cd ~/omageeko-profiles
cp -a profiles/_template "profiles/$(cat /sys/class/dmi/id/product_name)"
$EDITOR "profiles/$(cat /sys/class/dmi/id/product_name)/README.md"
```

Then, in order:

1. **`theme` / `terminal` / `browser`** — your preferences, one word each.
2. **`home/.config/hypr/monitors.lua`** — start from what the machine actually runs now
   (`hyprctl monitors` gives connector names, `description`, resolution and scale). Keep the
   catch-all rule first (`output = ""`, preferred, auto) so the laptop still works undocked, then
   add explicit rules only for the screens that need them, and prefer `desc:<make> <model> <serial>`
   over connector names when a dock renumbers outputs.
3. **`home/.config/hypr/input.lua`** — touchpad/gesture overrides only; the rest of Omarchy's input
   defaults stay in place.
4. **`host.packages`** — add a package only when a later layer or Omarchy needs it at runtime and
   nothing pulls it as a dependency. Write the *why* on the line above it.
5. **`README.md`** — the machine, the layout, the prerequisites, what is manual.
6. **Check and review**: `./check.sh profiles/<name>`; then read the diff like code.

Testing without touching the OS:

```bash
# does omageeko pick it? (preflight resolves the profile, changes nothing)
OMAGEEKO_HOSTS_DIR=$PWD/profiles ~/omageeko-immutable/sles/install.sh --dry-run

# rehearse a bare-metal profile in a SLES 16.1 Immutable VM: layer 05 runs when host.packages is set
OMAGEEKO_HOSTS_DIR=… ~/omageeko-immutable/sles/install.sh --profile <name>
```

After the real run: `sles/layers/04-session/verify.sh` (and layer 05's) must pass, and
`~/.local/state/omageeko/install-report.txt` records the profile that was used.

---

## 7. What a profile cannot carry

A profile only reaches `$HOME`, plus host packages through layer 05. These do **not** belong in it
and must be documented in the profile's README instead (and, if they become common, argued for in
omageeko-immutable as a layer):

- a **kernel** (the T2 example runs an Arch `linux-t2` kernel to get `apple-bce`/`hci_bcm4377`;
  SLES's kernel cannot drive those chips at all);
- `/etc` files: `modprobe.d`, `dracut.conf.d`, `pam.d`, `polkit-1`, `sysconfig`;
- udev rules, systemd units, service enablement;
- anything needing root at runtime.

Say so explicitly in the README with the exact file contents, so the next person (or agent) does not
have to rediscover it. `profiles/MacBookPro16,2/README.md` is the worked example.

---

## 8. Safety rules

1. **Never point one machine at another machine's profile.** Hardware facts are memorised in config
   syntax; the consequences are listed in
   [omageeko-immutable/sles/hosts/README.md](https://github.com/nunix/omageeko-immutable/blob/main/sles/hosts/README.md)
   (a forced `eDP-1` scale, the fingerprint greeter branch without a reader, DPMS kicks, module taint
   relaxation). Unknown machine → let it fall back to `kvm-guest`.
2. **`host.packages` lands in a root snapshot.** Review it: a package is a change to the host, not a
   preference.
3. **Profiles are copied into `$HOME`, not merged.** If a file here duplicates something Omarchy
   ships, Omarchy's updates stop reaching that path — keep overrides minimal.
4. **Commit messages carry the machine name**, e.g. `MacBookPro16,2: eDP-1 at 1.6, GDK scale 2`.

---

## 9. Versioning and maintenance

Profiles are read at run time from a working tree, so what was installed on a machine was whatever
`HEAD` was on that day. Keep the history linear on `main` (no force-pushes, no amend after a run),
and note in the profile's README the date and reason a layout was last changed. A profile should
survive an Omarchy bump on its own: it holds paths Omarchy does not own (`~/.config/hypr/*.lua`
overrides, `~/.config/omarchy/shell.json`, `~/.config/omageeko/*`), and only the *format* of those
files is affected by upstream changes.

---

## 10. The profiles in this repo

| Profile | Machine | What it carries |
|---|---|---|
| `_template` | none (skeleton) | empty comments explaining each file; copy it, do not install it |
| `MacBookPro16,2` | Apple MacBook Pro 16,2 (T2, bare metal) | eDP-1 alone at 1.6, touchpad/gestures, `lumon`/`ghostty`/`brave`, no host packages — a README with the T2 kernel, dracut, `brcmfmac` and bridgeOS prerequisites a profile cannot install, plus `touchid/` (the t2touch port, the lock-screen PAM integration, and paste-ready agent prompts for the kernel and firmware prerequisites) |

---

## 11. FAQ

**The run picked `kvm-guest` and ignored my profile.** The directory name must be exactly the DMI
product name (`cat /sys/class/dmi/id/product_name`), or pass `--profile <name>`. `check.sh` warns
when a profile's README does not mention its own DMI name.

**`No host profile '<name>' in … or …`.** The name is not in `$OMAGEEKO_HOSTS_DIR` *or*
`sles/hosts/`. Check `echo $OMAGEEKO_HOSTS_DIR` in the same environment as the run — sudo and the
resume unit do not inherit your shell.

**My monitors are sideways / scaled wrong.** Fix `monitors.lua` from `hyprctl monitors`, rerun layer
04 (`--phase user`), then `hyprctl reload`.

**Can a profile install a theme/terminal/browser?** No, it selects one that the layers already
provide (Flathub browser, Ghostty from layer 03, Omarchy's theme set).
