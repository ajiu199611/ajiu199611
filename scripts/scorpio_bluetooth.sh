#!/usr/bin/env bash
set -Eeuo pipefail

# Scorpio/天蝎 Bluetooth helper using bluetoothctl
# Requirements: bluez (bluetoothctl), awk, sed, grep, timeout

SCRIPT_NAME="$(basename "$0")"
DEFAULT_NAME_REGEX="天蝎|Scorpio|SCORPIO|scorpio"

print_help() {
  cat <<'EOF'
Scorpio/天蝎 Bluetooth helper

Usage:
  scorpio_bluetooth.sh scan [--name-regex REGEX] [--timeout SEC]
  scorpio_bluetooth.sh list [--paired|--trusted]
  scorpio_bluetooth.sh pair   [--addr MAC] [--name-regex REGEX]
  scorpio_bluetooth.sh connect[--addr MAC] [--name-regex REGEX]
  scorpio_bluetooth.sh trust  [--addr MAC] [--name-regex REGEX]
  scorpio_bluetooth.sh autoconnect [--interval SEC] [--name-regex REGEX]
  scorpio_bluetooth.sh power [on|off|status]
  scorpio_bluetooth.sh help

Options:
  --name-regex REGEX   Regex to match device name (default: 天蝎|Scorpio)
  --addr MAC           Device MAC address; if omitted, pick first matching name
  --timeout SEC        Scan timeout seconds (default: 8)
  --interval SEC       Interval for autoconnect loop (default: 10)

Examples:
  ./$SCRIPT_NAME scan --timeout 10
  ./$SCRIPT_NAME pair --name-regex "天蝎|Scorpio"
  ./$SCRIPT_NAME connect --addr AA:BB:CC:DD:EE:FF
EOF
}

require_tool() {
  local t="$1"
  command -v "$t" >/dev/null 2>&1 || {
    echo "Error: required tool '$t' not found in PATH" >&2
    exit 127
  }
}

bt() { bluetoothctl "$@"; }

get_power_state() {
  bt show | awk -F': ' '/Powered/ {print $2; exit}'
}

ensure_power_on() {
  if [[ "$(get_power_state)" != "yes" ]]; then
    bt power on >/dev/null || {
      echo "Failed to power on bluetooth" >&2
      exit 1
    }
    sleep 1
  fi
}

scan_devices() {
  local timeout_sec="$1"; shift || true
  ensure_power_on
  # Start scanning, stop after timeout
  timeout "$timeout_sec" bt scan on >/dev/null 2>&1 || true
  bt devices | sed 's/^Device //'
}

first_mac_by_name() {
  local name_regex="$1"
  scan_devices 6 | awk -v re="$name_regex" '$0 ~ re {print $1; exit}'
}

is_connected() {
  local mac="$1"
  bt info "$mac" 2>/dev/null | awk -F': ' '/Connected/ {print $2; exit}' | grep -qi '^yes$'
}

pair_device() {
  local mac="$1"
  ensure_power_on
  bt pair "$mac"
  bt trust "$mac" >/dev/null 2>&1 || true
}

connect_device() {
  local mac="$1"
  ensure_power_on
  if is_connected "$mac"; then
    echo "Already connected: $mac"
    return 0
  fi
  bt connect "$mac"
}

trust_device() {
  local mac="$1"
  ensure_power_on
  bt trust "$mac"
}

list_devices() {
  local filter="$1"
  case "$filter" in
    paired) bt paired-devices | sed 's/^Device //' ;;
    trusted) bt devices Trusted | sed 's/^Device //' || bt info | true ;;
    *) bt devices | sed 's/^Device //' ;;
  esac
}

autoconnect_loop() {
  local name_regex="$1"; shift
  local interval="$1"; shift
  ensure_power_on
  while true; do
    local mac
    mac=$(first_mac_by_name "$name_regex" || true)
    if [[ -n "${mac:-}" ]]; then
      if ! is_connected "$mac"; then
        echo "Attempting connect to $mac"
        bt connect "$mac" || true
      fi
    else
      echo "No device matching regex: $name_regex"
    fi
    sleep "$interval"
  done
}

main() {
  local cmd="${1:-help}"; shift || true

  # Allow help without requiring bluetoothctl
  if [[ "$cmd" == "help" || "$cmd" == "-h" || "$cmd" == "--help" ]]; then
    print_help
    return 0
  fi

  require_tool bluetoothctl
  require_tool awk
  require_tool sed
  require_tool grep
  require_tool timeout

  case "$cmd" in
    help|-h|--help)
      print_help ;;
    power)
      local sub="${1:-status}"; shift || true
      case "$sub" in
        on) ensure_power_on; echo "power: on" ;;
        off) bt power off; echo "power: off" ;;
        status) echo "power: $(get_power_state)" ;;
        *) echo "Unknown power subcommand: $sub" >&2; exit 2 ;;
      esac ;;
    scan)
      local timeout_sec=8 name_regex="$DEFAULT_NAME_REGEX"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --timeout) timeout_sec="$2"; shift 2 ;;
          --name-regex) name_regex="$2"; shift 2 ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      scan_devices "$timeout_sec" | awk -v re="$name_regex" '$0 ~ re'
      ;;
    list)
      local filter=""
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --paired) filter="paired"; shift ;;
          --trusted) filter="trusted"; shift ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      list_devices "$filter"
      ;;
    pair)
      local mac="" name_regex="$DEFAULT_NAME_REGEX"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --addr) mac="$2"; shift 2 ;;
          --name-regex) name_regex="$2"; shift 2 ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      if [[ -z "$mac" ]]; then mac=$(first_mac_by_name "$name_regex" || true); fi
      [[ -n "${mac:-}" ]] || { echo "No device found" >&2; exit 1; }
      pair_device "$mac"
      ;;
    connect)
      local mac="" name_regex="$DEFAULT_NAME_REGEX"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --addr) mac="$2"; shift 2 ;;
          --name-regex) name_regex="$2"; shift 2 ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      if [[ -z "$mac" ]]; then mac=$(first_mac_by_name "$name_regex" || true); fi
      [[ -n "${mac:-}" ]] || { echo "No device found" >&2; exit 1; }
      connect_device "$mac"
      ;;
    trust)
      local mac="" name_regex="$DEFAULT_NAME_REGEX"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --addr) mac="$2"; shift 2 ;;
          --name-regex) name_regex="$2"; shift 2 ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      if [[ -z "$mac" ]]; then mac=$(first_mac_by_name "$name_regex" || true); fi
      [[ -n "${mac:-}" ]] || { echo "No device found" >&2; exit 1; }
      trust_device "$mac"
      ;;
    autoconnect)
      local interval=10 name_regex="$DEFAULT_NAME_REGEX"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --interval) interval="$2"; shift 2 ;;
          --name-regex) name_regex="$2"; shift 2 ;;
          *) echo "Unknown option: $1" >&2; exit 2 ;;
        esac
      done
      autoconnect_loop "$name_regex" "$interval"
      ;;
    *)
      echo "Unknown command: $cmd" >&2
      print_help
      exit 2
      ;;
  esac
}

main "$@"
