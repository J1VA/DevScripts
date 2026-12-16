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
var_arm64="${var_arm64:-no}" # not tested on arm64; no arm64 host available to verify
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
    $STD apt update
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
    systemctl start 'tigervncserver@:1.service'
    msg_ok "Restarted VNC Service"
    msg_ok "Updated successfully!"
    exit
    ;;
  2)
    while true; do
      read -r -s -p "${TAB3}Choose a new VNC password (6-8 characters): " var_firefox_vnc_password
      echo
      read -r -s -p "${TAB3}Repeat the new VNC password: " var_firefox_vnc_password_confirm
      echo
      if [[ ! "$var_firefox_vnc_password" =~ ^.{6,8}$ ]]; then
        msg_warn "The VNC password must be between 6 and 8 characters."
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
    printf '%s' "$var_firefox_vnc_password" | tigervncpasswd -f >/home/firefox/.config/tigervnc/passwd
    unset var_firefox_vnc_password
    chown firefox:firefox /home/firefox/.config/tigervnc/passwd
    chmod 0600 /home/firefox/.config/tigervnc/passwd
    systemctl stop 'tigervncserver@:1.service'
    pkill -TERM -u firefox || true
    for _ in {1..10}; do
      pgrep -u firefox >/dev/null || break
      sleep 1
    done
    pkill -KILL -u firefox || true
    systemctl start 'tigervncserver@:1.service'
    msg_ok "Changed VNC Password"
    exit
    ;;
  esac
  exit
}

start
build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Connect with a VNC viewer to:${CL} ${GATEWAY}${BGN}${IP}:5901${CL}"
