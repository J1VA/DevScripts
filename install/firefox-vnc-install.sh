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
    read -r -s -p "${TAB3}Choose a VNC password (6-8 ASCII characters, no spaces): " var_firefox_vnc_password
    echo
    read -r -s -p "${TAB3}Repeat the VNC password: " var_firefox_vnc_password_confirm
    echo
    if [[ ! "$var_firefox_vnc_password" =~ ^[!-~]{6,8}$ ]]; then
      msg_warn "The password must be 6-8 ASCII characters without spaces."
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
if [[ "$var_firefox_vnc_password" =~ ^[!-~]{9,}$ ]]; then
  msg_warn "var_firefox_vnc_password is longer than 8 characters. Only the first 8 will be used."
  var_firefox_vnc_password="${var_firefox_vnc_password:0:8}"
fi
if [[ ! "$var_firefox_vnc_password" =~ ^[!-~]{6,8}$ ]]; then
  msg_error "var_firefox_vnc_password must be 6-8 ASCII characters without spaces."
  exit 1
fi
if [[ ! "$var_firefox_vnc_geometry" =~ ^([0-9]+)x([0-9]+)$ ]] || ((BASH_REMATCH[1] < 640 || BASH_REMATCH[1] > 7680 || BASH_REMATCH[2] < 480 || BASH_REMATCH[2] > 4320)); then
  msg_error "var_firefox_vnc_geometry must be WIDTHxHEIGHT between 640x480 and 7680x4320."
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
  fonts-noto-core \
  fonts-noto-color-emoji \
  libegl1 \
  libgl1-mesa-dri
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
passwd_tmp=$(mktemp /home/firefox/.config/tigervnc/.passwd.XXXXXX)
chown firefox:firefox "$passwd_tmp"
chmod 0600 "$passwd_tmp"
if ! printf '%s' "$var_firefox_vnc_password" | tigervncpasswd -f >"$passwd_tmp"; then
  rm -f "$passwd_tmp"
  msg_error "Could not generate the VNC password."
  exit 1
fi
mv "$passwd_tmp" /home/firefox/.config/tigervnc/passwd
cat <<EOF >/home/firefox/.config/tigervnc/config
session=openbox
geometry=$var_firefox_vnc_geometry
depth=24
securitytypes=tlsvnc,vncauth
localhost=no
acceptcuttext
sendcuttext
EOF
cat <<'EOF' >/home/firefox/.config/tigervnc/xstartup
#!/bin/sh
test x"$SHELL" = x"" && SHELL=/bin/bash
test x"$1" = x"" && set -- /usr/bin/openbox-session
if test -r /etc/default/keyboard && test -x /usr/bin/setxkbmap; then
  . /etc/default/keyboard
  /usr/bin/setxkbmap \
    -model "${XKBMODEL}" \
    -layout "${XKBLAYOUT}" \
    -variant "${XKBVARIANT}" \
    "${XKBOPTIONS}"
fi
"$SHELL" -l <<XSESSION_EOF
exec /etc/X11/Xsession "$@"
XSESSION_EOF
EOF
chmod 0755 /home/firefox/.config/tigervnc/xstartup
cp /etc/xdg/openbox/rc.xml /home/firefox/.config/openbox/rc.xml
perl -0pi -e 's#(<desktops>.*?<number>)[0-9]+(</number>)#${1}1${2}#s' /home/firefox/.config/openbox/rc.xml
sed -i 's#</applications>#    <application class="firefox*" role="browser">\n      <maximized>yes</maximized>\n      <decor>yes</decor>\n    </application>\n    <application class="Firefox*" role="browser">\n      <maximized>yes</maximized>\n      <decor>yes</decor>\n    </application>\n  </applications>#' /home/firefox/.config/openbox/rc.xml
grep -q '<number>1</number>' /home/firefox/.config/openbox/rc.xml
grep -q 'class="firefox\*"' /home/firefox/.config/openbox/rc.xml
grep -q '<maximized>yes</maximized>' /home/firefox/.config/openbox/rc.xml
cat <<'EOF' >/home/firefox/.config/openbox/autostart
#!/bin/sh
while true; do
  tigervncconfig -nowin
  sleep 2
done &
delay=2
while true; do
  started=$(date +%s)
  MOZ_CRASHREPORTER_DISABLE=1 MOZ_X11_EGL=1 firefox-esr
  elapsed=$(($(date +%s) - started))
  if [ "$elapsed" -ge 60 ]; then
    delay=2
  fi
  sleep "$delay"
  if [ "$elapsed" -lt 60 ] && [ "$delay" -lt 30 ]; then
    delay=$((delay * 2))
    if [ "$delay" -gt 30 ]; then
      delay=30
    fi
  fi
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
for _ in {1..15}; do
  if systemctl is-active --quiet 'tigervncserver@:1.service' && (exec 3<>/dev/tcp/127.0.0.1/5901) 2>/dev/null; then
    break
  fi
  sleep 1
done
if ! systemctl is-active --quiet 'tigervncserver@:1.service' || ! (exec 3<>/dev/tcp/127.0.0.1/5901) 2>/dev/null; then
  msg_error "VNC service did not start listening on port 5901."
  exit 1
fi
msg_ok "Started VNC Service"

motd_ssh
customize
cleanup_lxc
