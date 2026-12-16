#!/usr/bin/env bash
# Copyright (c) 2021-2026 community-scripts ORG
# Author: J1VA (J1VA)
# License: MIT | https://github.com/community-scripts/DevScripts/raw/main/LICENSE
# Source: https://www.mozilla.org/firefox/

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

var_firefox_vnc_password="${var_firefox_vnc_password:-}"
var_firefox_vnc_geometry="${var_firefox_vnc_geometry:-1920x1080}"

if [[ -z "$var_firefox_vnc_password" ]]; then
  if [[ ! -t 0 ]]; then
    msg_error "Set var_firefox_vnc_password for an unattended install."
    exit 1
  fi
  while true; do
    read -r -s -p "${TAB3}Choose a VNC password (6-8 characters): " var_firefox_vnc_password
    echo
    read -r -s -p "${TAB3}Repeat the VNC password: " var_firefox_vnc_password_confirm
    echo
    if [[ ! "$var_firefox_vnc_password" =~ ^.{6,8}$ ]]; then
      msg_warn "The password must be between 6 and 8 characters."
      continue
    fi
    if [[ "$var_firefox_vnc_password" != "$var_firefox_vnc_password_confirm" ]]; then
      msg_warn "The passwords do not match."
      continue
    fi
    break
  done
  unset var_firefox_vnc_password_confirm
fi
if [[ ! "$var_firefox_vnc_password" =~ ^.{6,8}$ ]]; then
  msg_error "var_firefox_vnc_password must be between 6 and 8 characters."
  exit 1
fi
if [[ ! "$var_firefox_vnc_geometry" =~ ^[0-9]+x[0-9]+$ ]]; then
  msg_error "var_firefox_vnc_geometry must use WIDTHxHEIGHT format, for example 1920x1080."
  exit 1
fi

msg_info "Installing Dependencies"
$STD apt install -y \
  firefox-esr \
  tigervnc-standalone-server \
  tigervnc-tools \
  openbox \
  dbus-x11 \
  fonts-dejavu-core \
  fonts-liberation \
  libegl1 \
  libgl1-mesa-dri \
  vainfo \
  x11-xserver-utils
msg_ok "Installed Dependencies"

msg_info "Creating Firefox User"
if ! id firefox >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash firefox
fi
install -d -o firefox -g firefox -m 0700 /home/firefox/.config/tigervnc
install -d -o firefox -g firefox -m 0755 /home/firefox/.config/openbox
install -d -o firefox -g firefox -m 0755 /home/firefox/Downloads
msg_ok "Created Firefox User"

setup_hwaccel firefox

msg_info "Configuring VNC"
printf '%s' "$var_firefox_vnc_password" | tigervncpasswd -f >/home/firefox/.config/tigervnc/passwd
chmod 0600 /home/firefox/.config/tigervnc/passwd
cat <<EOF >/home/firefox/.config/tigervnc/config
session=openbox
geometry=$var_firefox_vnc_geometry
depth=24
alwaysshared
securitytypes=vncauth,tlsvnc
localhost=no
acceptcuttext
sendcuttext
EOF
cp /etc/xdg/openbox/rc.xml /home/firefox/.config/openbox/rc.xml
sed -i 's#</applications>#    <application class="firefox*" role="browser">\n      <maximized>yes</maximized>\n      <decor>yes</decor>\n    </application>\n    <application class="Firefox*" role="browser">\n      <maximized>yes</maximized>\n      <decor>yes</decor>\n    </application>\n  </applications>#' /home/firefox/.config/openbox/rc.xml
grep -q 'class="firefox\*"' /home/firefox/.config/openbox/rc.xml
grep -q '<maximized>yes</maximized>' /home/firefox/.config/openbox/rc.xml
cat <<'EOF' >/home/firefox/.config/openbox/autostart
#!/bin/sh
tigervncconfig -nowin &
while true; do
  MOZ_CRASHREPORTER_DISABLE=1 MOZ_X11_EGL=1 firefox-esr
  sleep 2
done &
EOF
chmod 0755 /home/firefox/.config/openbox/autostart
chown -R firefox:firefox /home/firefox/.config /home/firefox/Downloads
cat <<'EOF' >/etc/tigervnc/vncserver.users
:1=firefox
EOF
unset var_firefox_vnc_password
msg_ok "Configured VNC"

msg_info "Starting VNC Service"
systemctl enable -q --now 'tigervncserver@:1.service'
msg_ok "Started VNC Service"

motd_ssh
customize
cleanup_lxc
