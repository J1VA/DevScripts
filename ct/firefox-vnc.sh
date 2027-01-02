#!/usr/bin/env bash
_CS_DEFAULT_URL="https://raw.githubusercontent.com/community-scripts/DevScripts/main"
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 community-scripts ORG
# Author: J1VA (J1VA)
# License: MIT | https://github.com/community-scripts/DevScripts/raw/main/LICENSE
# Source: https://www.mozilla.org/firefox/

APP="Firefox-VNC"
var_tags="${var_tags:-browser;firefox;vnc}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-2048}"
var_disk="${var_disk:-8}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
#var_arm64="${var_arm64:-no}" # unset = ask the user; set yes/no only when verified
var_unprivileged="${var_unprivileged:-1}"
var_nesting="${var_nesting:-1}"
var_gpu="${var_gpu:-yes}"
export var_firefox_vnc_password="${var_firefox_vnc_password:-}"
export var_firefox_vnc_geometry="${var_firefox_vnc_geometry:-1920x1080}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources
  if ! command -v firefox-esr >/dev/null 2>&1; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi
  CHOICE=$(msg_menu "Firefox-VNC Management" \
    "1" "Update Debian" \
    "2" "Change VNC Password")
  case $CHOICE in
  1)
    msg_info "Updating Debian"
    apt_update_safe
    $STD apt -o Dpkg::Options::="--force-confold" full-upgrade -y
    msg_ok "Updated Debian"
    msg_info "Restarting VNC Service"
    systemctl stop 'tigervncserver@:1.service'
    pkill -TERM -u firefox || true
    for _ in {1..10}; do
      pgrep -u firefox >/dev/null || break
      sleep 1
    done
    pkill -KILL -u firefox || true
    for _ in {1..5}; do
      pgrep -u firefox >/dev/null || break
      sleep 1
    done
    if pgrep -u firefox >/dev/null; then
      msg_error "Firefox processes did not stop. VNC was not restarted."
      exit 1
    fi
    systemctl start 'tigervncserver@:1.service'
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
    msg_ok "Restarted VNC Service"
    msg_ok "Updated successfully!"
    exit
    ;;
  2)
    while true; do
      read -r -s -p "${TAB3}Choose a new VNC password (6-8 ASCII characters, no spaces): " var_firefox_vnc_password
      echo
      read -r -s -p "${TAB3}Repeat the new VNC password: " var_firefox_vnc_password_confirm
      echo
      if [[ ! "$var_firefox_vnc_password" =~ ^[!-~]{6,8}$ ]]; then
        msg_warn "The VNC password must be 6-8 ASCII characters without spaces."
        continue
      fi
      if [[ "$var_firefox_vnc_password" != "$var_firefox_vnc_password_confirm" ]]; then
        msg_warn "The passwords do not match. Try again."
        continue
      fi
      break
    done
    unset var_firefox_vnc_password_confirm
    msg_info "Changing VNC Password"
    passwd_tmp=$(mktemp /home/firefox/.config/tigervnc/.passwd.XXXXXX)
    chown firefox:firefox "$passwd_tmp"
    chmod 0600 "$passwd_tmp"
    if ! printf '%s' "$var_firefox_vnc_password" | tigervncpasswd -f >"$passwd_tmp"; then
      rm -f "$passwd_tmp"
      unset var_firefox_vnc_password
      msg_error "Could not generate the new VNC password. The old password was kept."
      exit 1
    fi
    unset var_firefox_vnc_password
    mv "$passwd_tmp" /home/firefox/.config/tigervnc/passwd
    systemctl stop 'tigervncserver@:1.service'
    pkill -TERM -u firefox || true
    for _ in {1..10}; do
      pgrep -u firefox >/dev/null || break
      sleep 1
    done
    pkill -KILL -u firefox || true
    for _ in {1..5}; do
      pgrep -u firefox >/dev/null || break
      sleep 1
    done
    if pgrep -u firefox >/dev/null; then
      msg_error "Firefox processes did not stop. VNC was not restarted."
      exit 1
    fi
    systemctl start 'tigervncserver@:1.service'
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
    msg_ok "Changed VNC Password"
    msg_ok "Updated successfully!"
    exit
    ;;
  esac
  exit
}

start

if [[ -n "${mode:-}" && -z "$var_firefox_vnc_password" ]]; then
  msg_error "var_firefox_vnc_password is required for unattended installs."
  exit 64
fi
if [[ "$var_firefox_vnc_password" =~ ^[!-~]{9,}$ ]]; then
  msg_warn "var_firefox_vnc_password is longer than 8 characters. Only the first 8 will be used."
  var_firefox_vnc_password="${var_firefox_vnc_password:0:8}"
fi
if [[ -n "$var_firefox_vnc_password" && ! "$var_firefox_vnc_password" =~ ^[!-~]{6,8}$ ]]; then
  msg_error "var_firefox_vnc_password must be 6-8 ASCII characters without spaces."
  exit 64
fi
if [[ ! "$var_firefox_vnc_geometry" =~ ^([0-9]+)x([0-9]+)$ ]] || ((BASH_REMATCH[1] < 640 || BASH_REMATCH[1] > 7680 || BASH_REMATCH[2] < 480 || BASH_REMATCH[2] > 4320)); then
  msg_error "var_firefox_vnc_geometry must be WIDTHxHEIGHT between 640x480 and 7680x4320."
  exit 64
fi

build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}${IP}:5901${CL}"
