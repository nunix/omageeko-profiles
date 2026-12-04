#!/bin/bash
# check.sh — structure check for omageeko host profiles.
#
#   ./check.sh                       every profile under profiles/ (including _template)
#   ./check.sh profiles/MacBookPro16,2 profiles/_template
#
# Read-only: it never installs anything, never touches $HOME. It answers "would layer 04/05 accept
# this profile, and would a human understand it?" — the value checks mirror what
# sles/layers/04-session/install.sh and 05-hardware/install.sh actually do:
#   theme/terminal/browser  read with `tr -d '[:space:]'` and a `case` (unknown value = die)
#   host.packages           grep -vE '^[[:space:]]*(#|$)', one RPM name per line
#   home/                   copied file by file into $HOME
# Exit: 0 all clean, 1 at least one FAIL (warnings do not fail).

set -uo pipefail

TERMINALS="alacritty foot ghostty kitty"
BROWSERS="chromium brave"
fail=0 warn=0

ok()   { printf '  \e[32mok\e[0m    %s\n' "$*"; }
bad()  { printf '  \e[31mFAIL\e[0m  %s\n' "$*"; fail=1; }
note() { printf '  \e[33mwarn\e[0m  %s\n' "$*"; warn=1; }

check_one_profile() {
  local dir=${1%/} name
  name=$(basename "$dir")
  printf '\e[1m%s\e[0m\n' "$name"

  # --- name: what install.sh resolves (DMI product name, or whatever --profile says)
  [[ $name =~ ^[A-Za-z0-9._,-]+$ ]] && ok "name is a plain directory name" ||
    bad "name '$name' has characters a DMI product name never has (spaces, slashes, …)"

  # --- README: the reviewable part
  if [[ -f $dir/README.md ]]; then
    local lines; lines=$(grep -ce '[^[:space:]]' "$dir/README.md")
    (( lines >= 10 )) && ok "README.md ($lines non-empty lines)" || note "README.md is thin ($lines lines)"
    if [[ $name != _template ]] && ! grep -qF -- "$name" "$dir/README.md"; then
      note "README.md never mentions '$name' — say which machine this is"
    fi
  else
    bad "README.md missing (which machine, which assumptions, what is manual)"
  fi

  # --- the three one-word files
  local f word
  for f in theme terminal browser; do
    [[ -f $dir/$f ]] || continue
    word=$(tr -d '[:space:]' < "$dir/$f")
    if [[ -z $word ]]; then bad "$f is empty"; continue; fi
    if [[ $word == *[\ #]* ]]; then
      bad "$f is not a single token ('$word'): layer 04 strips whitespace and would die"
      continue
    fi
    case $f in
      terminal) [[ " $TERMINALS " == *" $word "* ]] && ok "terminal: $word" ||
                  bad "terminal '$word' is not one of: $TERMINALS (layer 04 dies)" ;;
      browser)  [[ " $BROWSERS " == *" $word "* ]] && ok "browser: $word" ||
                  bad "browser '$word' is not one of: $BROWSERS (layer 04 dies)" ;;
      theme)    ok "theme: $word (checked against Omarchy's set only at run time)" ;;
    esac
  done

  # --- host.packages
  if [[ -f $dir/host.packages ]]; then
    local n=0 line
    while IFS= read -r line; do
      [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
      if [[ ! $line =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]]; then
        bad "host.packages: '$line' is not a bare RPM name (no version, no options)"
      else
        n=$((n + 1))
      fi
    done < "$dir/host.packages"
    ok "host.packages: $n package(s) — layer 05 puts these in a root snapshot"
    [[ $n == 0 ]] && note "host.packages has no packages; keep the file as the review trail"
  else
    ok "host.packages absent (no machine-specific packages)"
  fi

  # --- home/: what layer 04 copies into $HOME
  if [[ -d $dir/home ]]; then
    local entries straye
    entries=$(find "$dir/home" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | paste -sd' ')
    straye=()
    while IFS= read -r e; do
      [[ $e == .config || $e == .local ]] || straye+=("$e")
    done < <(find "$dir/home" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort)
    (( ${#straye[@]} == 0 )) && ok "home/: $entries" ||
      bad "home/: unexpected top-level entries (${straye[*]}) — only .config/ and .local/ are copied into \$HOME"
    for p in $(find "$dir/home" -type l 2>/dev/null); do
      bad "home/: symlink ${p#"$dir"/} — the copy dereferences nothing; use a real file"
    done
    while IFS= read -r p; do
      (( $(stat -c %s "$p") > 200000 )) && note "home/: large file ${p#"$dir"/} ($(du -h "$p" | cut -f1)) — a dotfile override should be small"
    done < <(find "$dir/home" -type f)
    ok "home/: $(find "$dir/home" -type f | wc -l) file(s) to copy"
  else
    ok "home/ absent (no user-file overrides)"
  fi

  # --- things a profile must not try to own
  local stray
  for stray in host.remove packages kernel dracut udev etc; do
    [[ -e $dir/$stray ]] && bad "'$stray' is not a profile file: profiles carry \$HOME files, three words and host.packages; /etc, kernels and units belong in a layer"
  done
}

if (( $# )); then
  targets=("$@")
else
  shopt -s nullglob
  targets=(profiles/*/)
fi
(( ${#targets[@]} )) || { echo "No profiles found (run from the repo root)" >&2; exit 1; }

for t in "${targets[@]}"; do
  [[ -d $t ]] || { bad "$t is not a directory"; continue; }
  check_one_profile "$t"
done

printf '\n'
if (( fail )); then
  printf '\e[31mFAILED\e[0m — fix the FAIL lines above\n'; exit 1
fi
(( warn )) && printf '\e[33mok with warnings\e[0m\n' || printf '\e[32mall clean\e[0m\n'
exit 0
