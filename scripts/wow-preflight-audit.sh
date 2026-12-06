#!/usr/bin/env bash
# WOW VPS Preflight Audit
# Version: 0.1.0-dev
# Contract: read-only discovery only. This is an incomplete foundation and
# MUST NOT report READY until all planned phases and tests are implemented.

set -uo pipefail

readonly VERSION="0.1.0-dev"
readonly PHASE_CRITICAL="1 · Critical Gate"
readonly PHASE_BASELINE="2 · Basic System Inventory"

declare -a REPORT_PHASE=()
declare -a REPORT_STATUS=()
declare -a REPORT_ID=()
declare -a REPORT_DETAIL=()
CRITICAL_FAILURES=0

record() {
  local phase="$1" status="$2" id="$3" detail="$4"
  REPORT_PHASE+=("$phase")
  REPORT_STATUS+=("$status")
  REPORT_ID+=("$id")
  REPORT_DETAIL+=("$detail")
  printf '[%-7s] %-28s %s\n' "$status" "$id" "$detail"
  if [[ "$status" == "BLOCKED" ]]; then
    CRITICAL_FAILURES=$((CRITICAL_FAILURES + 1))
  fi
}

section() {
  printf '\n== %s ==\n' "$1"
}

check_command() {
  command -v "$1" >/dev/null 2>&1
}

section "WOW Preflight Audit $VERSION"
printf 'Mode: READ-ONLY (no installation or configuration changes)\n'
printf 'Scope: initial foundation only; full audit is not implemented.\n'

# Phase 1: Critical Gate. A failed gate is recorded, but independent checks
# continue so the report remains useful.
section "$PHASE_CRITICAL"

if [[ "$(id -u 2>/dev/null || printf 'unknown')" == "0" ]]; then
  record "$PHASE_CRITICAL" "PASS" "critical:root" "running with effective UID 0"
else
  record "$PHASE_CRITICAL" "BLOCKED" "critical:root" "root privileges are required for the complete VPS audit"
fi

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_ID="${ID:-unknown}"
  OS_VERSION="${VERSION_ID:-unknown}"
  case "$OS_ID" in
    ubuntu|debian)
      record "$PHASE_CRITICAL" "PASS" "critical:os" "supported family detected: $OS_ID $OS_VERSION"
      ;;
    *)
      record "$PHASE_CRITICAL" "BLOCKED" "critical:os" "unsupported or unverified OS family: $OS_ID $OS_VERSION"
      ;;
  esac
else
  OS_ID="unknown"
  OS_VERSION="unknown"
  record "$PHASE_CRITICAL" "BLOCKED" "critical:os" "/etc/os-release is missing or unreadable"
fi

if check_command systemctl && [[ -d /run/systemd/system ]]; then
  SD_STATE=""
  if SD_STATE="$(systemctl is-system-running 2>/dev/null)"; then
    SD_RC=0
  else
    SD_RC=$?
  fi
  # Normalize whitespace and reject multi-line/unexpected output.
  SD_STATE="$(printf '%s' "$SD_STATE" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  case "$SD_STATE" in
    running)
      record "$PHASE_CRITICAL" "PASS" "critical:systemd" "systemd state is running (exit=$SD_RC)"
      ;;
    degraded)
      record "$PHASE_CRITICAL" "WARNING" "critical:systemd" "systemd is active but degraded (exit=$SD_RC)"
      ;;
    starting|stopping)
      record "$PHASE_CRITICAL" "WARNING" "critical:systemd" "systemd transitional state: $SD_STATE (exit=$SD_RC)"
      ;;
    offline)
      record "$PHASE_CRITICAL" "BLOCKED" "critical:systemd" "systemd reports offline (exit=$SD_RC)"
      ;;
    *)
      record "$PHASE_CRITICAL" "BLOCKED" "critical:systemd" "systemd state is unknown or unrecognized: ${SD_STATE:-empty} (exit=$SD_RC)"
      ;;
  esac
elif ! check_command systemctl; then
  record "$PHASE_CRITICAL" "BLOCKED" "critical:systemd" "systemctl command is unavailable"
else
  record "$PHASE_CRITICAL" "BLOCKED" "critical:systemd" "systemd runtime directory /run/systemd/system is absent"
fi

ARCH="$(uname -m 2>/dev/null || printf 'unknown')"
case "$ARCH" in
  x86_64|aarch64)
    record "$PHASE_CRITICAL" "PASS" "critical:architecture" "supported architecture: $ARCH"
    ;;
  *)
    record "$PHASE_CRITICAL" "WARNING" "critical:architecture" "unverified architecture: $ARCH"
    ;;
esac

MISSING_TOOLS=()
for tool in awk sed grep df free uname id tr; do
  check_command "$tool" || MISSING_TOOLS+=("$tool")
done
if (("${#MISSING_TOOLS[@]}" == 0)); then
  record "$PHASE_CRITICAL" "PASS" "critical:utilities" "required baseline utilities are available"
else
  record "$PHASE_CRITICAL" "WARNING" "critical:utilities" "missing utilities: ${MISSING_TOOLS[*]}"
fi

# Phase 2: Basic inventory. These checks are independent of root and systemd.
section "$PHASE_BASELINE"

if [[ -r /proc/meminfo ]]; then
  MEM_TOTAL_KB="$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo)"
  MEM_AVAILABLE_KB="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo)"
  if [[ "$MEM_TOTAL_KB" =~ ^[0-9]+$ && "$MEM_AVAILABLE_KB" =~ ^[0-9]+$ ]]; then
    record "$PHASE_BASELINE" "PASS" "system:memory" "total=$((MEM_TOTAL_KB / 1024)) MiB; available=$((MEM_AVAILABLE_KB / 1024)) MiB"
  else
    record "$PHASE_BASELINE" "WARNING" "system:memory" "memory values could not be parsed from /proc/meminfo"
  fi
else
  record "$PHASE_BASELINE" "SKIPPED" "system:memory" "/proc/meminfo is unavailable"
fi

if check_command nproc; then
  CPU_COUNT="$(nproc 2>/dev/null || true)"
  if [[ "$CPU_COUNT" =~ ^[0-9]+$ && "$CPU_COUNT" -gt 0 ]]; then
    record "$PHASE_BASELINE" "PASS" "system:cpu" "logical CPU count=$CPU_COUNT"
  else
    record "$PHASE_BASELINE" "WARNING" "system:cpu" "nproc returned an unusable value"
  fi
else
  record "$PHASE_BASELINE" "SKIPPED" "system:cpu" "nproc is unavailable"
fi

if check_command df; then
  DISK_LINE="$(df -Pm / 2>/dev/null | awk 'NR==2 {print $2, $4; exit}')"
  read -r DISK_TOTAL_MB DISK_AVAILABLE_MB <<< "$DISK_LINE"
  if [[ "$DISK_TOTAL_MB" =~ ^[0-9]+$ && "$DISK_AVAILABLE_MB" =~ ^[0-9]+$ ]]; then
    record "$PHASE_BASELINE" "PASS" "system:disk" "root filesystem total=${DISK_TOTAL_MB} MB; available=${DISK_AVAILABLE_MB} MB"
  else
    record "$PHASE_BASELINE" "WARNING" "system:disk" "could not parse root filesystem capacity"
  fi
else
  record "$PHASE_BASELINE" "SKIPPED" "system:disk" "df is unavailable"
fi

section "Final"
printf 'Critical BLOCKED records: %s\n' "$CRITICAL_FAILURES"
printf 'FINAL STATUS: NOT_READY\n'
printf 'Reason: version %s is a partial foundation; network, firewall, SSH, updates, permissions, JSON output, and test harness are not implemented.\n' "$VERSION"
printf 'No changes were made to the host.\n'

# Intentionally non-zero: this partial script is not an approval to deploy.
exit 2
