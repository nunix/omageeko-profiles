#!/bin/bash
# omageeko: port of macintog/t2touch install.sh to omageeko-immutable (SLES/Leap
# transactional host, read-only /usr).  Differences from upstream:
#   * no pacman / dkms / mkinitcpio: kernel modules are built in an archlinux
#     podman container against linux-t2-headers from pkgs.omarchy.org and loaded
#     from /var/lib/omageeko/t2/modules by insmod (see NOTES.md)
#   * /usr cannot be written, so the PAM module lives in /opt/t2-touchid and is
#     referenced by absolute path; systemd units go to /etc/systemd/system
#   * the applesmc boot-state publisher is loaded by omageeko-t2-applesmc.service
#     instead of replacing the in-tree module on disk
# File layout otherwise follows upstream install.sh, so the units and the python
# daemon run unmodified.
set -euo pipefail

src=/var/lib/omageeko/t2/src
target=/opt/t2-touchid
t2modules=/var/lib/omageeko/t2/modules
target_user=${SUDO_USER:-nunix}
target_uid=$(id -u "$target_user")
target_gid=$(id -g "$target_user")
target_home=$(getent passwd "$target_user" | cut -d: -f6)
interface=${T2_IFACE:-enp230s0f1u1}
peer=${T2_PEER:-fe80::aede:48ff:fe33:4455}

die() { echo "omageeko-t2: $*" >&2; exit 1; }
[[ $(id -u) -eq 0 ]] || die "run with sudo"

echo "== staging $target"
install -d -m 0755 "$target" "$target/src" "$target/bin" /usr/local/lib/t2-touchid
install -d -m 0700 \
  /var/lib/t2-touchid /var/lib/t2-touchid/activation \
  /var/lib/t2-touchid/biolockout /var/lib/t2-touchid/catacomb \
  /var/lib/t2-touchid/fprint-sequence /var/lib/t2-touchid/mutations \
  /var/lib/t2-touchid/native-match /var/lib/t2-touchid/native-recovery-artifacts \
  /var/lib/t2-touchid/users /var/lib/t2-touchid/replacement-archive \
  /var/lib/t2-touchid/recovery-anchors /var/lib/t2-touchid/external-reconciliation-backups \
  "/var/lib/t2-touchid/users/$target_uid" \
  "/var/lib/t2-touchid/users/$target_uid/identities"
install -d -m 0700 /run/t2-touchid/workers
install -d -m 0755 /usr/local/share/polkit-1/actions

install -m 0755 "$src"/src/*.py "$target/src/"
install -m 0755 "$src/src/t2_touchid_cli.py" /usr/local/bin/t2touch
for command in status list count verify; do
  install -m 0755 "$src/src/t2-touchid-client.sh" "/usr/local/sbin/t2-touchid-$command"
done
for pair in \
  "t2-touchid-delete.sh:t2-touchid-delete:0755" \
  "t2-touchid-purge.sh:t2-touchid-purge:0755" \
  "t2-touchid-doctor.py:t2-touchid-doctor:0755" \
  "t2-touchid-inventory.py:t2-touchid-inventory:0755" \
  "t2-touchid-identities.py:t2-touchid-identities:0755" \
  "t2-touchid-provision-catacomb.py:t2-touchid-provision-catacomb:0755" \
  "t2-touchid-identify-finger.py:t2-touchid-identify-finger:0755" \
  "t2-touchid-manage.py:t2-touchid-manage:0755" \
  "t2-touchid-baseline.py:t2-touchid-baseline:0755" \
  "t2-acm-preflight.py:t2-acm-preflight:0755" \
  "t2-touchid-enroll.py:t2-touchid-enroll:0755" \
  "t2-touchid-user-map.py:t2-touchid-user-map:0755" \
  "t2-native-authority-rebind.py:t2-native-authority-rebind:0755" \
  "t2-touchid-user-broker-gate.py:t2-touchid-user-broker-gate:0755" \
  "t2-touchid-fprint-status.py:t2-touchid-fprint-status:0755" \
  "t2-touchid-fprint-enrollment-gate.py:t2-touchid-fprint-enrollment-gate:0755" \
  "t2-touchid-post-reboot.py:t2-touchid-post-reboot:0755" \
  "t2-fprint-enrollment-worker.py:t2-fprint-enrollment-worker:0700" \
  "t2-fprint-delete-worker.py:t2-fprint-delete-worker:0700" \
  ; do
  IFS=: read -r from to mode <<<"$pair"
  install -m "$mode" "$src/src/$from" "/usr/local/sbin/$to"
done
install -m 0755 "$src/src/t2-aks-tool" /usr/local/sbin/t2-aks-tool
install -m 0755 "$src/src/t2-pam-fingerprint-prompt" /usr/local/sbin/t2-pam-fingerprint-prompt
# PAM module: /usr/lib/security is read-only here; PAM accepts an absolute path.
install -m 0755 "$src/src/pam_t2touch_action_prompt.so" "$target/pam_t2touch_action_prompt.so"
for pair in \
  "t2-keybag-load.sh:t2-keybag-load:0755" \
  "t2-keybag-unlock.sh:t2-keybag-unlock:0700" \
  "t2-pam-unlock.sh:t2-pam-unlock:0700" \
  "t2-pam-fingerprint-ready.sh:t2-pam-fingerprint-ready:0700" \
  "t2-credential-unlock.sh:t2-credential-unlock:0700" \
  "t2-biometric-ready.sh:t2-biometric-ready:0700" \
  "t2-biometric-port-refresh.sh:t2-biometric-port-refresh:0700" \
  "t2-bridge-network-prepare.sh:t2-bridge-network-prepare:0700" \
  "t2-sep-prerequisite-ready.sh:t2-sep-prerequisite-ready:0700" \
  "t2-bridge-network-ready.sh:t2-bridge-network-ready:0700" \
  ; do
  IFS=: read -r from to mode <<<"$pair"
  install -m "$mode" "$src/src/$from" "/usr/local/sbin/$to"
done
# Loader/unloader: patched to insmod/rmmod the container-built module because
# /usr/lib/modules is read-only (no modprobe path for out-of-tree modules).
install -m 0700 "$src/omageeko-t2-sep-transport-load.sh" /usr/local/sbin/t2-sep-transport-load
install -m 0700 "$src/omageeko-t2-sep-transport-unload.sh" /usr/local/sbin/t2-sep-transport-unload
install -m 0755 "$src/src/t2-fprintd-enroll-tui-launch.sh" /usr/local/sbin/t2-fprintd-enroll-tui-launch

install -m 0755 "$src/src/t2-catacomb-fixture-check.py" "$target/bin/t2-catacomb-fixture-check"
for pair in \
  "t2-aks-observe-test.py:t2-aks-observe-test" \
  "t2-acm-lifecycle-test.py:t2-acm-lifecycle-test" \
  "t2-acm-policy-preflight.py:t2-acm-policy-preflight" \
  "t2-acm-authorize-test.py:t2-acm-authorize-test" \
  "t2-acm-identity-secret-test.py:t2-acm-identity-secret-test" \
  "t2-touchid-enroll-test.py:t2-touchid-enroll-test" \
  "t2-fprintd-enroll-tui-launch.sh:t2-fprintd-enroll-tui-launch" \
  "t2-native-enroll-tui-launch.sh:t2-native-enroll-tui-launch" \
  "t2-fprintd-preview-tui-launch.sh:t2-fprintd-preview-tui-launch" \
  "t2-fprintd-verify-tui-launch.sh:t2-fprintd-verify-tui-launch" \
  "t2-sudo-pam-test-launch.sh:t2-sudo-pam-test-launch" \
  "t2-fprintd-negative-tui-launch.sh:t2-fprintd-negative-tui-launch" \
  "t2-fprintd-delete-tui-launch.sh:t2-fprintd-delete-tui-launch" \
  "t2-new-finger-tui-launch.sh:t2-native-new-finger-tui-launch" \
  "t2-match-tui-launch.sh:t2-native-match-tui-launch" \
  "t2-negative-tui-launch.sh:t2-native-negative-tui-launch" \
  "t2-second-finger-tui-launch.sh:t2-second-finger-tui-launch" \
  ; do
  IFS=: read -r from to <<<"$pair"
  [[ -f $src/src/$from ]] || continue
  install -m 0755 "$src/src/$from" "$target/bin/$to"
done
for command in t2-native-enroll t2-native-enroll-tui t2-native-match t2-native-provision \
  t2-native-provision-verify t2-native-provisioning-preflight t2-native-replace \
  t2-native-replace-activate t2-second-finger-ceremony; do
  install -m 0755 "$src/src/t2-research-command.sh" "$target/bin/$command"
done
install -m 0644 "$src/README.md" "$target/README.md"
install -m 0644 "$src/ROADMAP.md" "$target/ROADMAP.md"
install -m 0644 "$src/polkit/org.t2linux.touchid.policy" \
  /usr/local/share/polkit-1/actions/org.t2linux.touchid.policy

echo "== python runtime"
if [[ ! -x $target/.venv/bin/python ]]; then
  python3 -m venv "$target/.venv"
  ( cd "$src" && "$target/.venv/bin/pip" install -q --require-hashes --only-binary=:all: \
    -r requirements-build-hashed.txt )
  # lzfse: the hashed list only carries cp314 wheels; this host is 3.13.
  ( cd "$src" && "$target/.venv/bin/pip" install -q --require-hashes \
    --no-build-isolation -r /var/lib/omageeko/t2/req-nolzfse.txt )
fi
"$target/.venv/bin/python" -c 'import dbus_next, pymobiledevice3' || die "python deps"
chmod -R go+rX "$target/.venv"

echo "== configuration"
if [[ ! -f /etc/t2-touchid.conf ]]; then
  install -m 0600 "$src/t2-touchid.conf.example" /etc/t2-touchid.conf
fi
set_conf() {  # set_conf KEY VALUE
  if grep -q "^$1=" /etc/t2-touchid.conf; then
    sed -i "s|^$1=.*|$1=$2|" /etc/t2-touchid.conf
  else
    printf '%s=%s\n' "$1" "$2" >>/etc/t2-touchid.conf
  fi
}
set_conf T2_TOUCHID_USER "$target_user"
set_conf T2_TOUCHID_INTERFACE "$interface"
set_conf T2_TOUCHID_HOST "$peer"
set_conf T2_TOUCHID_AUTHORITY_MODE linux-native
for kv in T2_TOUCHID_MACOS_USER_ID=501 T2_TOUCHID_SPECIAL_BAG=-501 \
  T2_TOUCHID_AUTO_SYNC_ADAPTIVE=0 T2_TOUCHID_ENABLE_ACM_RESEARCH=0 \
  T2_TOUCHID_PROBE_CAPABILITIES=0 T2_TOUCHID_ENABLE_IDENTITY_PROVISIONING=0 \
  T2_TOUCHID_ENABLE_IDENTITY_REPLACEMENT=0 T2_TOUCHID_INVENTORY_ONLY=0 \
  T2_TOUCHID_AKS_PLATFORM_ASID=0 T2_TOUCHID_AKS_PLATFORM_CDHASH= \
  T2_TOUCHID_MACOS_APP_VERSION=0 T2_TOUCHID_SEP_EPOCH_MAJOR=1 \
  T2_TOUCHID_SEP_EPOCH_MINOR=0 T2_TOUCHID_XART_OS_UUID_FILE= \
  T2_TOUCHID_DEFER_XART_PUBLISH=0 T2_TOUCHID_REQUIRE_ORACLE_SKS_READY=0 \
  T2_TOUCHID_XART_OS_UUID= ; do
  set_conf "${kv%%=*}" "${kv#*=}"
done
chmod 0600 /etc/t2-touchid.conf

echo "== private identity credential"
cred=/etc/credstore.encrypted/t2-touchid-password
if [[ ! -e $cred ]]; then
  install -d -m 0700 /etc/credstore.encrypted
  secret=$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')
  ( umask 077; printf '%s\n' "$secret" | systemd-creds encrypt \
      --name=t2-touchid-password - "$cred" ) || die "systemd-creds"
  unset secret
  chmod 0600 "$cred"
fi

echo "== modules and units"
install -d -m 0755 /etc/modprobe.d /etc/systemd/system /etc/dbus-1/system.d /etc/tmpfiles.d
install -m 0644 "$src/modprobe.d/t2-sep-transport-autoload.conf" \
  /etc/modprobe.d/t2-sep-transport-autoload.conf
cat >/etc/modprobe.d/t2-sep-boot-state.conf <<'EOF'
options applesmc t2_sep_boot_state=1 t2_sep_epoch_major=1 t2_sep_epoch_minor=0
EOF
chmod 0644 /etc/modprobe.d/t2-sep-boot-state.conf
install -m 0644 \
  "$src/systemd/system/fprintd.service" \
  "$src/systemd/system/t2-biometric-port-refresh.service" \
  "$src/systemd/system/t2-biometric-ready.service" \
  "$src/systemd/system/t2-bridge-network-ready@.service" \
  "$src/systemd/system/t2-bridge-network.service" \
  "$src/systemd/system/t2-credential-unlock.service" \
  "$src/systemd/system/t2-interactive-unlock.service" \
  "$src/systemd/system/t2-keybag-load.service" \
  "$src/systemd/system/t2-native-first-run.service" \
  "$src/systemd/system/t2-sep-transport.service" \
  "$src/systemd/system/t2-touchid-adaptive-sync.service" \
  "$src/systemd/system/t2-touchid-post-reboot.service" \
  /etc/systemd/system/
install -m 0644 "$src/systemd/tmpfiles.d/t2-touchid.conf" /etc/tmpfiles.d/t2-touchid.conf
systemd-tmpfiles --create /etc/tmpfiles.d/t2-touchid.conf >/dev/null

install -d -m 0755 /etc/systemd/system/fprintd.service.d
printf '[Service]\nBindReadOnlyPaths=%s\n' "$target_home" \
  >/etc/systemd/system/fprintd.service.d/05-account-home.conf
printf '[Unit]\n# Linux-native E4 authority owns activation; no macOS keybag unit dependency.\n' \
  >/etc/systemd/system/fprintd.service.d/10-authority.conf
install -d -m 0755 /etc/systemd/system/t2-native-first-run.service.d
printf '[Service]\nSetCredential=t2-touchid-password:native-first-run-credential-unavailable\nLoadCredentialEncrypted=t2-touchid-password:/etc/credstore.encrypted/t2-touchid-password\n' \
  >/etc/systemd/system/t2-native-first-run.service.d/10-authority.conf
install -d -m 0755 /etc/systemd/system/t2-touchid-adaptive-sync.service.d
printf '[Service]\nBindReadOnlyPaths=%s\nEnvironment=SUDO_UID=%s\n' \
  "$target_home" "$target_uid" \
  >/etc/systemd/system/t2-touchid-adaptive-sync.service.d/05-account-home.conf
chmod 0644 /etc/systemd/system/fprintd.service.d/*.conf \
  /etc/systemd/system/t2-native-first-run.service.d/*.conf \
  /etc/systemd/system/t2-touchid-adaptive-sync.service.d/*.conf

cat >/etc/dbus-1/system.d/99-t2-touchid-fprint.conf <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <policy context="default"><deny send_destination="net.reactivated.Fprint"/></policy>
  <policy user="root"><allow own="net.reactivated.Fprint"/><allow send_destination="net.reactivated.Fprint"/></policy>
  <policy user="$target_user"><allow send_destination="net.reactivated.Fprint"/></policy>
</busconfig>
EOF
chmod 0644 /etc/dbus-1/system.d/99-t2-touchid-fprint.conf

install -d -o "$target_user" -g "$target_gid" -m 0755 "$target_home/.config/systemd/user"
install -o "$target_user" -g "$target_gid" -m 0644 \
  "$src"/systemd/user/*.service "$target_home/.config/systemd/user/"

echo "== applesmc boot-state publisher unit"
cat >/etc/systemd/system/omageeko-t2-applesmc.service <<'EOF'
[Unit]
Description=omageeko: patched applesmc with the T2 SEP boot-state publisher
DefaultDependencies=no
After=systemd-modules-load.service
Before=omageeko-t2-sep-transport.service display-manager.service t2fanrd.service
ConditionPathExists=/var/lib/omageeko/t2/modules/applesmc.ko

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'if [ -d /sys/module/applesmc ]; then modprobe -r applesmc || exit 1; fi; insmod /var/lib/omageeko/t2/modules/applesmc.ko t2_sep_boot_state=1 t2_sep_epoch_major=1 t2_sep_epoch_minor=0'
StandardError=journal

[Install]
WantedBy=sysinit.target
EOF
chmod 0644 /etc/systemd/system/omageeko-t2-applesmc.service

echo "== transport module artifacts"
install -d -m 0755 "$t2modules"
install -m 0644 "$src/src/t2_sep_transport.ko" "$t2modules/t2_sep_transport.ko"
install -m 0644 "$src/src/t2_sep_transport.ko" /usr/local/lib/t2-touchid/t2_sep_transport.ko
install -m 0644 "$src/packaging/applesmc-t2touch/applesmc.ko" "$t2modules/applesmc.ko"

systemctl daemon-reload
echo "staged. next: install the patched loader, enable units, reboot."
