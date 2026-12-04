# _template — skeleton for a new profile

Copy this directory to `profiles/<DMI product name>/` on the machine (`cat
/sys/class/dmi/id/product_name`) and replace the values. It is a valid profile as it stands, so
`check.sh` accepts it; nothing installs it because no machine is called `_template`.

Every file here is optional — delete what the machine does not need — but the three one-word files
must stay one word: a comment inside them becomes part of the value and layer 04 aborts
(`Unknown terminal in …`).

| File | What to put in it |
|---|---|
| `theme` | an Omarchy theme name, applied with `omarchy-theme-set` (`lumon`, `tokyo-night`, …) |
| `terminal` | `alacritty`, `foot`, `ghostty` or `kitty` — must exist on the machine |
| `browser` | `brave` or `chromium` (Omarchy's names; both come from Flathub) |
| `host.packages` | host RPMs this machine's *hardware* needs, one per line, with a comment saying why. Often empty |
| `home/…` | overrides copied into `$HOME` by layer 04; keep them to `~/.config/` and `~/.local/` |

What this profile does **not** cover — a kernel, `/etc` (/etc/modprobe.d, /etc/dracut.conf.d,
/etc/pam.d, …), udev rules, systemd units. Write those in this README as prerequisites instead, with
the exact contents; see `../MacBookPro16,2/README.md` for a worked example.
