#!/usr/bin/env bash
# WOW VPS Preflight Audit
# Version: 0.2.0-dev
# Read-only inventory and readiness evidence. No installation or mutation.
set -uo pipefail

readonly VERSION="0.2.0-dev"
readonly ROOTFS="${WOW_AUDIT_ROOT:-/}"
readonly MODE="${1:---human}"
declare -a R_PHASE=() R_STATUS=() R_ID=() R_DETAIL=()
CRITICAL_FAILURES=0
WARNINGS=0
BLOCKED_COUNT=0
SKIPPED_COUNT=0

root_path() { printf '%s%s' "${ROOTFS%/}" "$1"; }
has() { command -v "$1" >/dev/null 2>&1; }
trim() { sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }

record() {
  local phase="$1" status="$2" id="$3" detail="$4"
  case "$status" in PASS|WARNING|BLOCKED|SKIPPED) ;; *) status="WARNING"; detail="internal invalid status; $detail" ;; esac
  R_PHASE+=("$phase"); R_STATUS+=("$status"); R_ID+=("$id"); R_DETAIL+=("$detail")
  printf '[%-7s] %-30s %s\n' "$status" "$id" "$detail" >&2
  case "$status" in
    BLOCKED) CRITICAL_FAILURES=$((CRITICAL_FAILURES + 1)); BLOCKED_COUNT=$((BLOCKED_COUNT + 1));;
    WARNING) WARNINGS=$((WARNINGS + 1));;
    SKIPPED) SKIPPED_COUNT=$((SKIPPED_COUNT + 1));;
  esac
}
section() { printf '\n== %s ==\n' "$1" >&2; }
is_root() { [[ "$(id -u 2>/dev/null || printf 1)" == 0 ]]; }
readable() { [[ -r "$(root_path "$1")" ]]; }

if [[ "$MODE" != "--human" && "$MODE" != "--json" ]]; then
  printf 'Usage: %s [--human|--json]\n' "$0" >&2
  exit 64
fi
printf 'WOW Preflight Audit %s | READ-ONLY | no host configuration changes\n' "$VERSION" >&2

# 1. Critical gate. Independent inventory continues even when a gate fails.
section "1. Critical Gate"
if is_root; then record "critical" "PASS" "critical:root" "effective UID is root"
else record "critical" "BLOCKED" "critical:root" "root required for complete audit; independent checks will continue"; fi

OS_ID=unknown OS_VERSION=unknown
if readable /etc/os-release; then
  # Parse only ID and VERSION_ID; do not source an untrusted file.
  OS_ID="$(awk -F= '$1=="ID" {gsub(/"/,"",$2); print $2; exit}' "$(root_path /etc/os-release)")"
  OS_VERSION="$(awk -F= '$1=="VERSION_ID" {gsub(/"/,"",$2); print $2; exit}' "$(root_path /etc/os-release)")"
  case "$OS_ID" in
    ubuntu|debian) record "critical" "PASS" "critical:os" "OS family=$OS_ID version=${OS_VERSION:-unknown}";;
    *) record "critical" "BLOCKED" "critical:os" "unsupported/unverified OS family=$OS_ID version=${OS_VERSION:-unknown}";;
  esac
else record "critical" "BLOCKED" "critical:os" "/etc/os-release missing or unreadable"; fi

if has systemctl && [[ -d "$(root_path /run/systemd/system)" ]]; then
  SD_OUT="$(systemctl is-system-running 2>&1)"; SD_RC=$?
  SD_LINE_COUNT="$(printf '%s\n' "$SD_OUT" | awk 'NF {n++} END {print n+0}')"
  SD_STATE="$(printf '%s\n' "$SD_OUT" | tr -d '\r' | trim)"
  if [[ "$SD_LINE_COUNT" != 1 || -z "$SD_STATE" ]]; then
    record "critical" "WARNING" "critical:systemd" "systemctl returned empty or multi-line state output (exit=$SD_RC)"
  else
    case "$SD_STATE" in
      running)
        if ((SD_RC==0)); then record "critical" "PASS" "critical:systemd" "systemd running (exit=$SD_RC)"
        else record "critical" "WARNING" "critical:systemd" "systemd said running but exit code was inconsistent (exit=$SD_RC)"; fi
        ;;
      degraded) record "critical" "WARNING" "critical:systemd" "systemd active but degraded (exit=$SD_RC)";;
      starting|stopping|maintenance|initializing) record "critical" "WARNING" "critical:systemd" "systemd transitional/maintenance state=$SD_STATE (exit=$SD_RC)";;
      offline) record "critical" "BLOCKED" "critical:systemd" "systemd reports offline (exit=$SD_RC)";;
      *) record "critical" "WARNING" "critical:systemd" "unknown systemd state=$SD_STATE (exit=$SD_RC)";;
    esac
  fi
elif ! has systemctl; then record "critical" "BLOCKED" "critical:systemd" "systemctl unavailable"
else record "critical" "BLOCKED" "critical:systemd" "systemd runtime directory absent"; fi
ARCH="$(uname -m 2>/dev/null || printf unknown)"
case "$ARCH" in x86_64|aarch64) record "critical" "PASS" "critical:architecture" "architecture=$ARCH";;
  *) record "critical" "WARNING" "critical:architecture" "unverified architecture=$ARCH";; esac

BASE_MISSING=()
for c in awk sed grep df free uname id tr head stat find paste cut date; do has "$c" || BASE_MISSING+=("$c"); done
if (("${#BASE_MISSING[@]}" == 0)); then record "critical" "PASS" "critical:utilities" "baseline utilities available"
else record "critical" "WARNING" "critical:utilities" "missing: ${BASE_MISSING[*]}"; fi

# 2. Hardware and filesystem inventory.
section "2. Hardware"
MEM_FILE="$(root_path /proc/meminfo)"
if [[ -r "$MEM_FILE" ]]; then
  MT="$(awk '/^MemTotal:/ {print $2;exit}' "$MEM_FILE")"
  MA="$(awk '/^MemAvailable:/ {print $2;exit}' "$MEM_FILE")"
  if [[ "$MT" =~ ^[0-9]+$ && "$MA" =~ ^[0-9]+$ ]]; then
    RAM_MIB=$((MT/1024))
    if ((RAM_MIB>=1024)); then
      record "hardware" "PASS" "system:memory" "total=$RAM_MIB MiB; available=$((MA/1024)) MiB"
    else
      record "hardware" "WARNING" "system:memory" "RAM below 1024 MiB minimum target: total=$RAM_MIB MiB; available=$((MA/1024)) MiB"
    fi
  else record "hardware" "WARNING" "system:memory" "MemTotal/MemAvailable not parseable"; fi
else record "hardware" "SKIPPED" "system:memory" "/proc/meminfo unavailable"; fi

if has nproc && CPU="$(nproc 2>/dev/null)" && [[ "$CPU" =~ ^[0-9]+$ ]] && ((CPU>0)); then
  record "hardware" "PASS" "system:cpu" "logical CPUs=$CPU"
else record "hardware" "WARNING" "system:cpu" "CPU count unavailable or invalid"; fi

if has free; then
  SWAP="$(free -b 2>/dev/null | awk '/^Swap:/ {print $2, $3;exit}')"
  read -r ST SU <<< "$SWAP"
  if [[ "$ST" =~ ^[0-9]+$ && "$SU" =~ ^[0-9]+$ ]]; then
    record "hardware" "PASS" "system:swap" "swap total=$((ST/1048576)) MiB; used=$((SU/1048576)) MiB"
  else record "hardware" "WARNING" "system:swap" "swap data unavailable"; fi
else record "hardware" "SKIPPED" "system:swap" "free command unavailable"; fi

if has df; then
  DL="$(df -Pm "$(root_path /)" 2>/dev/null | awk 'NR==2 {print $2, $4;exit}')"
  read -r DT DA <<< "$DL"
  if [[ "$DT" =~ ^[0-9]+$ && "$DA" =~ ^[0-9]+$ ]]; then
    if ((DT>=10240)); then
      record "hardware" "PASS" "system:disk" "root filesystem total=${DT} MB; available=${DA} MB (>=10240 MB)"
    elif ((DT>=2048)); then
      record "hardware" "WARNING" "system:disk" "root filesystem total=${DT} MB; available=${DA} MB (below 10240 MB target)"
    else
      record "hardware" "BLOCKED" "system:disk" "root filesystem total=${DT} MB; below 2048 MB minimum"
    fi
  else record "hardware" "WARNING" "system:disk" "root filesystem capacity could not be parsed"; fi
else record "hardware" "SKIPPED" "system:disk" "df unavailable"; fi

# 3. Network: address scope is not proof of Internet reachability.
section "3. Network"
if has ip; then
  ADDR4="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  ADDR6="$(ip -6 -o addr show scope global 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  ROUTE4="$(ip -4 route show default 2>/dev/null | head -n 1)"
  ROUTE6="$(ip -6 route show default 2>/dev/null | head -n 1)"
  if [[ -n "$ADDR4" ]]; then record "network" "PASS" "network:ipv4-address" "global-scope IPv4 address(es)=$ADDR4 (reachability not proven)"; else record "network" "WARNING" "network:ipv4-address" "no global-scope IPv4 address detected"; fi
  if [[ -n "$ADDR6" ]]; then record "network" "PASS" "network:ipv6-address" "global-scope IPv6 address(es)=$ADDR6 (reachability not proven)"; else record "network" "WARNING" "network:ipv6-address" "no global-scope IPv6 address detected"; fi
  if [[ "$ROUTE4" =~ ^default([[:space:]]|$) ]]; then record "network" "PASS" "network:ipv4-route" "default route present"
  elif [[ -z "$ROUTE4" ]]; then record "network" "WARNING" "network:ipv4-route" "no IPv4 default route"
  else record "network" "WARNING" "network:ipv4-route" "IPv4 route output not recognized; route state is unknown"; fi
  if [[ "$ROUTE6" =~ ^default([[:space:]]|$) ]]; then record "network" "PASS" "network:ipv6-route" "default route present"
  elif [[ -z "$ROUTE6" ]]; then record "network" "WARNING" "network:ipv6-route" "no IPv6 default route; IPv6 leak prevention still requires client-side testing"
  else record "network" "WARNING" "network:ipv6-route" "IPv6 route output not recognized; route state is unknown"; fi
else
  for id in ipv4-address ipv6-address ipv4-route ipv6-route; do record "network" "SKIPPED" "network:$id" "iproute2 command unavailable"; done
fi

if has getent; then
  DNS_OUT="$(getent ahostsv4 example.com 2>/dev/null)"; DNS_RC=$?
  DNS_IPV4="$(printf '%s\n' "$DNS_OUT" | awk '
    NF {
      n=split($1, octets, ".")
      if (n==4 && octets[1] ~ /^[0-9]+$/ && octets[2] ~ /^[0-9]+$/ && octets[3] ~ /^[0-9]+$/ && octets[4] ~ /^[0-9]+$/ &&
          octets[1]>=0 && octets[1]<=255 && octets[2]>=0 && octets[2]<=255 && octets[3]>=0 && octets[3]<=255 && octets[4]>=0 && octets[4]<=255) {
        print $1; exit
      }
    }')"
  if ((DNS_RC==0)) && [[ -n "$DNS_IPV4" ]]; then record "network" "PASS" "network:dns" "system resolver returned an IPv4 answer for example.com"
  elif ((DNS_RC!=0)); then record "network" "WARNING" "network:dns" "system resolver lookup failed"
  else record "network" "WARNING" "network:dns" "resolver returned no recognizable IPv4 address"; fi
else record "network" "SKIPPED" "network:dns" "getent unavailable"; fi

if has curl; then
  if curl --silent --show-error --fail --location --max-time 6 --output /dev/null https://example.com 2>/dev/null; then
    record "network" "PASS" "network:https-tcp443" "bounded HTTPS request succeeded; TCP/TLS path works"
  else record "network" "WARNING" "network:https-tcp443" "bounded HTTPS probe failed"; fi
else record "network" "SKIPPED" "network:https-tcp443" "curl unavailable"; fi

if has ss; then
  LISTEN_TCP="$(ss -H -ltn 2>/dev/null | awk 'END {print NR+0}')"
  LISTEN_UDP="$(ss -H -lun 2>/dev/null | awk 'END {print NR+0}')"
  record "network" "PASS" "network:listeners" "local listening sockets: TCP=$LISTEN_TCP UDP=$LISTEN_UDP"
else record "network" "SKIPPED" "network:listeners" "ss unavailable"; fi
record "network" "WARNING" "network:udp443" "UDP reachability cannot be established reliably by a local listener inventory; verify with provider/network-side test"
record "network" "WARNING" "network:dns-leak" "server-side resolver probe does not prove client DNS privacy; test from each client"
record "network" "WARNING" "network:ipv6-leak" "server address inventory does not prove tunnel/client IPv6 routing; test full-tunnel behavior on clients"

# 4. Firewall aggregation. Conservative evidence model; no backend is modified.
section "4. Firewall"
FW_TOOLING=false FW_NEEDS_ROOT=false FW_UNKNOWN_STATE=false FW_UNKNOWN_POLICY=false FW_CONFLICT=false FW_RESTRICTIVE=false FW_RUNNING=false FW_RULESET=false
FW_IPV6_POLICY_CONFIRMED=false
FW_DETAILS=()

if has ufw; then
  FW_TOOLING=true
  UFW_OUT="$(ufw status verbose 2>&1)"; UFW_RC=$?
  if printf '%s' "$UFW_OUT" | grep -Eqi 'permission denied|must be run as root|not permitted'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("ufw=needs-root")
  elif ((UFW_RC!=0)); then FW_UNKNOWN_STATE=true; FW_DETAILS+=("ufw=unknown-state")
  elif printf '%s' "$UFW_OUT" | grep -Eqi '^Status: active'; then
    FW_RUNNING=true
    if printf '%s' "$UFW_OUT" | grep -Eqi 'Default: deny \(incoming\)'; then
      UFW_IPV6_CONFIG="$(root_path /etc/default/ufw)"
      if [[ -r "$UFW_IPV6_CONFIG" ]] && grep -qx 'IPV6=yes' "$UFW_IPV6_CONFIG"; then
        FW_RESTRICTIVE=true; FW_IPV6_POLICY_CONFIRMED=true; FW_DETAILS+=("ufw=active-default-deny-incoming-ipv6-enabled")
      else
        FW_RESTRICTIVE=true; FW_UNKNOWN_POLICY=true; FW_DETAILS+=("ufw=active-default-deny-ipv6-config-unverified-or-disabled")
      fi
    elif printf '%s' "$UFW_OUT" | grep -Eqi 'Default: allow \(incoming\)'; then FW_CONFLICT=true; FW_DETAILS+=("ufw=active-default-allow-incoming")
    else FW_UNKNOWN_POLICY=true; FW_DETAILS+=("ufw=active-policy-unknown"); fi
  elif printf '%s' "$UFW_OUT" | grep -Eqi '^Status: inactive'; then FW_DETAILS+=("ufw=inactive")
  else FW_UNKNOWN_STATE=true; FW_DETAILS+=("ufw=unrecognized"); fi
fi

if has firewall-cmd; then
  FW_TOOLING=true
  FC_OUT="$(firewall-cmd --state 2>&1)"; FC_RC=$?
  if printf '%s' "$FC_OUT" | grep -Eqi 'permission denied|not authorized'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("firewalld=needs-root")
  elif ((FC_RC!=0)); then
    if printf '%s' "$FC_OUT" | grep -Eqi 'not running|not active'; then FW_DETAILS+=("firewalld=inactive")
    else FW_UNKNOWN_STATE=true; FW_DETAILS+=("firewalld=unknown-state"); fi
  elif [[ "$FC_OUT" == *running* ]]; then FW_RUNNING=true; FW_UNKNOWN_POLICY=true; FW_DETAILS+=("firewalld=running-zone-policy-not-fully-parsed")
  else FW_UNKNOWN_STATE=true; FW_DETAILS+=("firewalld=unrecognized"); fi
fi

if has nft; then
  FW_TOOLING=true
  NFT_OUT="$(nft list ruleset 2>&1)"; NFT_RC=$?
  if printf '%s' "$NFT_OUT" | grep -Eqi 'permission denied|operation not permitted'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("nft=needs-root")
  elif ((NFT_RC!=0)); then FW_UNKNOWN_STATE=true; FW_DETAILS+=("nft=unknown-state")
  elif [[ -n "$NFT_OUT" ]]; then
    FW_RULESET=true
    # Three-state text parser for visible base chains with hook input.
    # Braces inside quoted strings are a known limitation; this is not full nft semantics.
    NFT_PARSE="$(printf '%s\n' "$NFT_OUT" | awk '
      BEGIN { in_chain=0; depth=0; input_count=0; drop_count=0; accept_count=0; partial_count=0; failed=0 }
      {
        line=$0
        if (!in_chain && index(line, "chain ") > 0 && index(line, "{") > 0) {
          in_chain=1; depth=1; has_input=0; policy=""; unreviewed_verdict=0; next
        }
        if (in_chain) {
          opens=gsub(/[{]/, "{", line)
          closes=gsub(/[}]/, "}", line)
          if (index(line, "hook input") > 0) has_input=1
          if (index(line, "policy drop") > 0) policy="drop"
          else if (index(line, "policy reject") > 0) policy="reject"
          else if (index(line, "policy accept") > 0) policy="accept"
          # Default policy alone is not enough to prove a base chain restrictive.
          # Verdict accepts and control-flow to other chains need semantic evaluation.
          if (line ~ /(^|[;[:space:]])(accept|jump|goto|vmap|queue|return)([;[:space:]]|$)/) unreviewed_verdict=1
          depth += opens - closes
          if (depth < 0) failed=1
          if (depth == 0) {
            if (has_input) {
              input_count++
              if ((policy=="drop" || policy=="reject") && !unreviewed_verdict) drop_count++
              else if (policy=="accept") accept_count++
              else partial_count++
            }
            in_chain=0
          }
        }
      }
      END {
        if (failed || in_chain) print "parse-failed|" input_count "|" drop_count "|" accept_count "|" partial_count
        else if (input_count==0 || partial_count>0) print "parsed-partially|" input_count "|" drop_count "|" accept_count "|" partial_count
        else print "parsed-completely|" input_count "|" drop_count "|" accept_count "|" partial_count
      }
    ')"
    IFS='|' read -r NFT_PARSE_STATE NFT_INPUT_COUNT NFT_DROP_COUNT NFT_ACCEPT_COUNT NFT_PARTIAL_COUNT <<< "$NFT_PARSE"
    # Until every nftables family, referenced chain, set/map and packet path
    # is semantically evaluated, a non-empty ruleset is never sufficient for PASS.
    # The parser below remains diagnostic only.
    FW_UNKNOWN_POLICY=true
    FW_DETAILS+=("nft=non-empty-ruleset-semantic-analysis-not-implemented")
    case "$NFT_PARSE_STATE" in
      parsed-completely)
        if ((NFT_INPUT_COUNT>0 && NFT_DROP_COUNT==NFT_INPUT_COUNT && NFT_ACCEPT_COUNT==0)); then
          FW_RESTRICTIVE=true; FW_DETAILS+=("nft=parsed-completely-all-input-chains-restrictive")
        elif ((NFT_ACCEPT_COUNT>0 && NFT_DROP_COUNT>0)); then
          FW_CONFLICT=true; FW_DETAILS+=("nft=parsed-completely-mixed-input-policies")
        elif ((NFT_ACCEPT_COUNT>0)); then
          FW_CONFLICT=true; FW_DETAILS+=("nft=parsed-completely-input-accept-policy")
        else
          FW_UNKNOWN_POLICY=true; FW_DETAILS+=("nft=parsed-completely-no-restrictive-input-policy")
        fi
        ;;
      parsed-partially)
        FW_UNKNOWN_POLICY=true; FW_DETAILS+=("nft=parsed-partially-input-chain-policy-unknown; chains=$NFT_INPUT_COUNT; drop=$NFT_DROP_COUNT; accept=$NFT_ACCEPT_COUNT; partial=$NFT_PARTIAL_COUNT")
        ;;
      *)
        FW_UNKNOWN_STATE=true; FW_DETAILS+=("nft=parse-failed")
        ;;
    esac
  else FW_DETAILS+=("nft=empty-ruleset"); fi
fi

for cmd in iptables ip6tables; do
  if has "$cmd"; then
    FW_TOOLING=true
    IPT_OUT="$("$cmd" -S INPUT 2>&1)"; IPT_RC=$?
    if printf '%s' "$IPT_OUT" | grep -Eqi 'permission denied|must be root|operation not permitted'; then
      FW_NEEDS_ROOT=true; FW_DETAILS+=("$cmd=needs-root")
    elif ((IPT_RC!=0)); then
      FW_UNKNOWN_STATE=true; FW_DETAILS+=("$cmd=unknown-state")
    elif printf '%s\n' "$IPT_OUT" | grep -Eq '^-P INPUT DROP$'; then
      if printf '%s\n' "$IPT_OUT" | grep -Eq '^-A INPUT([[:space:]]|$)'; then
        FW_UNKNOWN_POLICY=true; FW_DETAILS+=("$cmd=INPUT-DROP-rules-not-semantically-reviewed")
      else
        FW_RESTRICTIVE=true; FW_DETAILS+=("$cmd=INPUT-DROP-no-rules-observed")
        [[ "$cmd" == ip6tables ]] && FW_IPV6_POLICY_CONFIRMED=true
      fi
    elif printf '%s\n' "$IPT_OUT" | grep -Eq '^-P INPUT ACCEPT$'; then
      FW_CONFLICT=true; FW_DETAILS+=("$cmd=INPUT-ACCEPT")
    else
      FW_UNKNOWN_POLICY=true; FW_DETAILS+=("$cmd=INPUT-policy-unknown")
    fi
  fi
done

# Active IPv6 needs explicit IPv6 firewall evidence; IPv4-only evidence is insufficient.
if [[ -n "${ADDR6:-}" || "${ROUTE6:-}" =~ ^default([[:space:]]|$) ]]; then
  if [[ "$FW_IPV6_POLICY_CONFIRMED" != true ]]; then
    FW_UNKNOWN_POLICY=true
    FW_DETAILS+=("ipv6=active-but-no-explicit-ipv6-firewall-evidence")
  fi
fi

FW_SUMMARY="${FW_DETAILS[*]:-no-firewall-tool-detected}"
if [[ "$FW_TOOLING" == false ]]; then record "firewall" "WARNING" "fw:effective" "no supported firewall inspection tool found"
elif [[ "$FW_NEEDS_ROOT" == true && "$FW_RESTRICTIVE" == false && "$FW_RUNNING" == false && "$FW_RULESET" == false ]]; then record "firewall" "SKIPPED" "fw:effective" "all available backend evidence requires root; $FW_SUMMARY"
elif [[ "$FW_UNKNOWN_STATE" == true ]]; then record "firewall" "WARNING" "fw:effective" "backend state could not be established; $FW_SUMMARY"
elif [[ "$FW_UNKNOWN_POLICY" == true ]]; then record "firewall" "WARNING" "fw:effective" "active/present backend policy is not fully understood; $FW_SUMMARY"
elif [[ "$FW_CONFLICT" == true ]]; then record "firewall" "WARNING" "fw:effective" "potential permissive or conflicting backend policy; $FW_SUMMARY"
elif [[ "$FW_NEEDS_ROOT" == true ]]; then record "firewall" "WARNING" "fw:effective" "one or more backends could not be inspected with current privileges; $FW_SUMMARY"
elif [[ "$FW_RESTRICTIVE" == true ]]; then record "firewall" "PASS" "fw:effective" "restrictive policy evidence observed; not proof of complete packet-path security; $FW_SUMMARY"
elif [[ "$FW_RUNNING" == true || "$FW_RULESET" == true ]]; then record "firewall" "WARNING" "fw:effective" "firewall present/running but restrictive policy not established; $FW_SUMMARY"
else record "firewall" "WARNING" "fw:effective" "no restrictive active policy established; $FW_SUMMARY"; fi

# 5. SSH, active services and listening sockets.
section "5. Services and SSH"
if has ss; then
  PORTS="$(ss -H -ltn 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  record "services" "PASS" "services:tcp-listeners" "TCP listening endpoints=${PORTS:-none}"
else record "services" "SKIPPED" "services:tcp-listeners" "ss unavailable"; fi

SSHD_CONFIG="$(root_path /etc/ssh/sshd_config)"
if [[ -f "$SSHD_CONFIG" ]]; then
  if has stat; then
    SSH_META="$(stat -c '%a:%u:%g' "$SSHD_CONFIG" 2>/dev/null || true)"
    SSH_MODE="${SSH_META%%:*}"; SSH_OWNER="$(printf '%s' "$SSH_META" | cut -d: -f2)"
    if [[ "$SSH_OWNER" == 0 && "$SSH_MODE" =~ ^[0-7]{3,4}$ ]] && (( (8#$SSH_MODE & 0022) == 0 )); then
      record "services" "PASS" "ssh:config-permissions" "sshd_config root-owned and not group/world writable (mode=$SSH_MODE; 0644 is acceptable)"
    else record "services" "WARNING" "ssh:config-permissions" "sshd_config ownership/mode needs review (metadata=$SSH_META)"; fi
  else record "services" "SKIPPED" "ssh:config-permissions" "stat unavailable"; fi
  if has sshd && is_root; then
    if sshd -t -f "$SSHD_CONFIG" >/dev/null 2>&1; then
      record "services" "PASS" "ssh:config-syntax" "sshd configuration syntax valid"
    else
      record "services" "WARNING" "ssh:config-syntax" "sshd -t reported configuration errors"
    fi
  else record "services" "SKIPPED" "ssh:config-syntax" "sshd unavailable or root required"; fi
else record "services" "WARNING" "ssh:config" "sshd_config not found; SSH may be absent or configured elsewhere"; fi

if has systemctl && [[ -d "$(root_path /run/systemd/system)" ]]; then
  RUNNING_SERVICES="$(systemctl list-units --type=service --state=running --no-legend --no-pager 2>/dev/null | awk 'END {print NR+0}')"
  record "services" "PASS" "services:running-count" "systemd running service count=$RUNNING_SERVICES"
else record "services" "SKIPPED" "services:running-count" "systemd runtime unavailable"; fi

# 6. Updates. Simulation only; no apt update/install/upgrade is performed.
section "6. Updates"
if [[ "$OS_ID" == ubuntu || "$OS_ID" == debian ]]; then
  LIST_DIR="$(root_path /var/lib/apt/lists)"
  NOW="$(date +%s 2>/dev/null || printf 0)"
  LATEST=0
  if [[ -d "$LIST_DIR" ]] && has find; then
    while IFS= read -r mt; do [[ "$mt" =~ ^[0-9]+$ ]] && ((mt>LATEST)) && LATEST=$mt; done < <(find "$LIST_DIR" -maxdepth 1 -type f -name '*Packages*' -printf '%T@\n' 2>/dev/null | awk '{printf "%d\n",$1}')
  fi
  if ((LATEST==0 || NOW==0)); then INDEX_FRESH="unknown"
  elif ((LATEST>NOW+300)); then INDEX_FRESH="unknown(clock-skew)"
  elif ((NOW-LATEST<=604800)); then INDEX_FRESH="fresh-estimate"
  elif ((NOW-LATEST<=1209600)); then INDEX_FRESH="aging-estimate"
  else INDEX_FRESH="stale-estimate"; fi

  if has apt-get; then
    APT_SIM="$(apt-get -s -o Debug::NoLocking=1 upgrade 2>&1)"; APT_RC=$?
    if ((APT_RC!=0)); then record "updates" "SKIPPED" "updates:apt-simulation" "apt-get simulation failed; index=$INDEX_FRESH"
    elif printf '%s\n' "$APT_SIM" | grep -Eq '^[0-9]+ upgraded, [0-9]+ newly installed'; then
      UPGRADES="$(printf '%s\n' "$APT_SIM" | awk '/^[0-9]+ upgraded, [0-9]+ newly installed/ {print $1;exit}')"
      if [[ "$UPGRADES" =~ ^[0-9]+$ ]] && ((UPGRADES>0)); then record "updates" "WARNING" "updates:apt-simulation" "$UPGRADES package upgrade(s) indicated by simulation; index=$INDEX_FRESH"
      elif [[ "$INDEX_FRESH" == fresh-estimate ]]; then record "updates" "WARNING" "updates:apt-simulation" "no upgrade count indicated; simulation is not a full security audit; index=$INDEX_FRESH"
      else record "updates" "WARNING" "updates:apt-simulation" "no upgrade count indicated but package index freshness is $INDEX_FRESH"; fi
    else record "updates" "WARNING" "updates:apt-simulation" "simulation output not recognized; index=$INDEX_FRESH"; fi
  else record "updates" "SKIPPED" "updates:apt-simulation" "apt-get unavailable; index=$INDEX_FRESH"; fi

  # Do not invoke unattended-upgrade: even dry-run behavior may write logs
  # on some package-manager versions. Strict read-only mode reports this gate
  # as unverified rather than risking a filesystem mutation.
  record "updates" "SKIPPED" "updates:unattended-policy" "not executed under strict read-only contract; unattended policy remains unverified"
else
  record "updates" "SKIPPED" "updates:apt-simulation" "APT checks apply only to verified Debian/Ubuntu family"
  record "updates" "SKIPPED" "updates:unattended-policy" "APT checks apply only to verified Debian/Ubuntu family"
fi

# 7. Sensitive path permissions. No file contents or key material are read.
section "7. Permissions"
check_sensitive_path() {
  local path="$1" expected="$2" label="$3" meta mode uid
  local full; full="$(root_path "$path")"
  if [[ ! -e "$full" && ! -L "$full" ]]; then record "permissions" "SKIPPED" "$label" "path absent: $path"; return; fi
  if [[ -L "$full" ]]; then record "permissions" "WARNING" "$label" "sensitive path is a symlink: $path"; return; fi
  if ! has stat; then record "permissions" "SKIPPED" "$label" "stat unavailable"; return; fi
  meta="$(stat -c '%a:%u' "$full" 2>/dev/null || true)"
  mode="${meta%%:*}"; uid="${meta##*:}"
  if [[ "$uid" != 0 || ! "$mode" =~ ^[0-7]{3,4}$ ]]; then record "permissions" "WARNING" "$label" "owner/mode could not be validated (metadata=$meta)"
  elif (( (8#$mode & expected) != 0 )); then record "permissions" "WARNING" "$label" "permissions too broad for $path (mode=$mode)"
  else record "permissions" "PASS" "$label" "root-owned and restrictive mode=$mode"; fi
}
if is_root; then
  check_sensitive_path /etc/ssh/ssh_host_ed25519_key 0077 "permissions:ssh-host-private-key"
  check_sensitive_path /etc/ssh/ssh_host_rsa_key 0077 "permissions:ssh-host-private-key-rsa"
  check_sensitive_path /root/.ssh 0077 "permissions:root-ssh-directory"
  check_sensitive_path /etc/wireguard 0077 "permissions:wireguard-directory"
else
  for label in ssh-host-private-key ssh-host-private-key-rsa root-ssh-directory wireguard-directory; do record "permissions" "SKIPPED" "permissions:$label" "root required to validate protected path ownership and modes"; done
fi

# 8. Verdict. READY is deliberately withheld until integration and test gates are complete.
section "8. Final"
FINAL_STATUS="READY"
if ((CRITICAL_FAILURES>0)); then FINAL_STATUS="NOT_READY"
elif ((WARNINGS>0 || SKIPPED_COUNT>0)); then FINAL_STATUS="READY_WITH_WARNINGS"; fi
# This development build is not yet a release candidate, regardless of host evidence.
FINAL_STATUS="NOT_READY"
printf 'Records: %s | BLOCKED=%s WARNING=%s SKIPPED=%s\n' "${#R_ID[@]}" "$BLOCKED_COUNT" "$WARNINGS" "$SKIPPED_COUNT" >&2
printf 'FINAL STATUS: %s\n' "$FINAL_STATUS" >&2
printf 'Development gate: NOT_READY until isolated harness, complete parser review, and clean Ubuntu VM validation pass.\n' >&2

if [[ "$MODE" == "--json" ]]; then
  if has python3; then
    python3 -c 'import json,sys
status=sys.argv[1]; blocked=int(sys.argv[2]); n=int(sys.argv[3]); a=sys.argv[4:]; p=a[:n]; s=a[n:2*n]; ids=a[2*n:3*n]; d=a[3*n:4*n]
print(json.dumps({"version":"0.2.0-dev","final_status":status,"critical_failures":blocked,"results":[{"phase":p[i],"status":s[i],"id":ids[i],"detail":d[i]} for i in range(n)]},ensure_ascii=False))' "$FINAL_STATUS" "$CRITICAL_FAILURES" "${#R_ID[@]}" "${R_PHASE[@]}" "${R_STATUS[@]}" "${R_ID[@]}" "${R_DETAIL[@]}"
  else printf '{"version":"0.2.0-dev","final_status":"NOT_READY","error":"python3 unavailable"}\n'; fi
fi
exit 2
\n'* ]]; then
    record "critical" "WARNING" "critical:systemd" "systemctl returned empty or multi-line state output (exit=$SD_RC)"
  else
    case "$SD_STATE" in
      running)
        if ((SD_RC==0)); then record "critical" "PASS" "critical:systemd" "systemd running (exit=$SD_RC)"
        else record "critical" "WARNING" "critical:systemd" "systemd said running but exit code was inconsistent (exit=$SD_RC)"; fi
        ;;
      degraded) record "critical" "WARNING" "critical:systemd" "systemd active but degraded (exit=$SD_RC)";;
      starting|stopping|maintenance|initializing) record "critical" "WARNING" "critical:systemd" "systemd transitional/maintenance state=$SD_STATE (exit=$SD_RC)";;
      offline) record "critical" "BLOCKED" "critical:systemd" "systemd reports offline (exit=$SD_RC)";;
      *) record "critical" "WARNING" "critical:systemd" "unknown systemd state=$SD_STATE (exit=$SD_RC)";;
    esac
  fi
elif ! has systemctl; then record "critical" "BLOCKED" "critical:systemd" "systemctl unavailable"
else record "critical" "BLOCKED" "critical:systemd" "systemd runtime directory absent"; fi

ARCH="$(uname -m 2>/dev/null || printf unknown)"
case "$ARCH" in x86_64|aarch64) record "critical" "PASS" "critical:architecture" "architecture=$ARCH";;
  *) record "critical" "WARNING" "critical:architecture" "unverified architecture=$ARCH";; esac

BASE_MISSING=()
for c in awk sed grep df free uname id tr head stat find paste cut date; do has "$c" || BASE_MISSING+=("$c"); done
if (("${#BASE_MISSING[@]}" == 0)); then record "critical" "PASS" "critical:utilities" "baseline utilities available"
else record "critical" "WARNING" "critical:utilities" "missing: ${BASE_MISSING[*]}"; fi

# 2. Hardware and filesystem inventory.
section "2. Hardware"
MEM_FILE="$(root_path /proc/meminfo)"
if [[ -r "$MEM_FILE" ]]; then
  MT="$(awk '/^MemTotal:/ {print $2;exit}' "$MEM_FILE")"
  MA="$(awk '/^MemAvailable:/ {print $2;exit}' "$MEM_FILE")"
  if [[ "$MT" =~ ^[0-9]+$ && "$MA" =~ ^[0-9]+$ ]]; then
    RAM_MIB=$((MT/1024))
    if ((RAM_MIB>=1024)); then
      record "hardware" "PASS" "system:memory" "total=$RAM_MIB MiB; available=$((MA/1024)) MiB"
    else
      record "hardware" "WARNING" "system:memory" "RAM below 1024 MiB minimum target: total=$RAM_MIB MiB; available=$((MA/1024)) MiB"
    fi
  else record "hardware" "WARNING" "system:memory" "MemTotal/MemAvailable not parseable"; fi
else record "hardware" "SKIPPED" "system:memory" "/proc/meminfo unavailable"; fi

if has nproc && CPU="$(nproc 2>/dev/null)" && [[ "$CPU" =~ ^[0-9]+$ ]] && ((CPU>0)); then
  record "hardware" "PASS" "system:cpu" "logical CPUs=$CPU"
else record "hardware" "WARNING" "system:cpu" "CPU count unavailable or invalid"; fi

if has free; then
  SWAP="$(free -b 2>/dev/null | awk '/^Swap:/ {print $2, $3;exit}')"
  read -r ST SU <<< "$SWAP"
  if [[ "$ST" =~ ^[0-9]+$ && "$SU" =~ ^[0-9]+$ ]]; then
    record "hardware" "PASS" "system:swap" "swap total=$((ST/1048576)) MiB; used=$((SU/1048576)) MiB"
  else record "hardware" "WARNING" "system:swap" "swap data unavailable"; fi
else record "hardware" "SKIPPED" "system:swap" "free command unavailable"; fi

if has df; then
  DL="$(df -Pm "$(root_path /)" 2>/dev/null | awk 'NR==2 {print $2, $4;exit}')"
  read -r DT DA <<< "$DL"
  if [[ "$DT" =~ ^[0-9]+$ && "$DA" =~ ^[0-9]+$ ]]; then
    if ((DT>=10240)); then
      record "hardware" "PASS" "system:disk" "root filesystem total=${DT} MB; available=${DA} MB (>=10240 MB)"
    elif ((DT>=2048)); then
      record "hardware" "WARNING" "system:disk" "root filesystem total=${DT} MB; available=${DA} MB (below 10240 MB target)"
    else
      record "hardware" "BLOCKED" "system:disk" "root filesystem total=${DT} MB; below 2048 MB minimum"
    fi
  else record "hardware" "WARNING" "system:disk" "root filesystem capacity could not be parsed"; fi
else record "hardware" "SKIPPED" "system:disk" "df unavailable"; fi

# 3. Network: address scope is not proof of Internet reachability.
section "3. Network"
if has ip; then
  ADDR4="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  ADDR6="$(ip -6 -o addr show scope global 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  ROUTE4="$(ip -4 route show default 2>/dev/null | head -n 1)"
  ROUTE6="$(ip -6 route show default 2>/dev/null | head -n 1)"
  if [[ -n "$ADDR4" ]]; then record "network" "PASS" "network:ipv4-address" "global-scope IPv4 address(es)=$ADDR4 (reachability not proven)"; else record "network" "WARNING" "network:ipv4-address" "no global-scope IPv4 address detected"; fi
  if [[ -n "$ADDR6" ]]; then record "network" "PASS" "network:ipv6-address" "global-scope IPv6 address(es)=$ADDR6 (reachability not proven)"; else record "network" "WARNING" "network:ipv6-address" "no global-scope IPv6 address detected"; fi
  if [[ "$ROUTE4" =~ ^default([[:space:]]|$) ]]; then record "network" "PASS" "network:ipv4-route" "default route present"
  elif [[ -z "$ROUTE4" ]]; then record "network" "WARNING" "network:ipv4-route" "no IPv4 default route"
  else record "network" "WARNING" "network:ipv4-route" "IPv4 route output not recognized; route state is unknown"; fi
  if [[ "$ROUTE6" =~ ^default([[:space:]]|$) ]]; then record "network" "PASS" "network:ipv6-route" "default route present"
  elif [[ -z "$ROUTE6" ]]; then record "network" "WARNING" "network:ipv6-route" "no IPv6 default route; IPv6 leak prevention still requires client-side testing"
  else record "network" "WARNING" "network:ipv6-route" "IPv6 route output not recognized; route state is unknown"; fi
else
  for id in ipv4-address ipv6-address ipv4-route ipv6-route; do record "network" "SKIPPED" "network:$id" "iproute2 command unavailable"; done
fi

if has getent; then
  DNS_OUT="$(getent ahostsv4 example.com 2>/dev/null)"; DNS_RC=$?
  DNS_IPV4="$(printf '%s\n' "$DNS_OUT" | awk '
    NF {
      n=split($1, octets, ".")
      if (n==4 && octets[1] ~ /^[0-9]+$/ && octets[2] ~ /^[0-9]+$/ && octets[3] ~ /^[0-9]+$/ && octets[4] ~ /^[0-9]+$/ &&
          octets[1]>=0 && octets[1]<=255 && octets[2]>=0 && octets[2]<=255 && octets[3]>=0 && octets[3]<=255 && octets[4]>=0 && octets[4]<=255) {
        print $1; exit
      }
    }')"
  if ((DNS_RC==0)) && [[ -n "$DNS_IPV4" ]]; then record "network" "PASS" "network:dns" "system resolver returned an IPv4 answer for example.com"
  elif ((DNS_RC!=0)); then record "network" "WARNING" "network:dns" "system resolver lookup failed"
  else record "network" "WARNING" "network:dns" "resolver returned no recognizable IPv4 address"; fi
else record "network" "SKIPPED" "network:dns" "getent unavailable"; fi

if has curl; then
  if curl --silent --show-error --fail --location --max-time 6 --output /dev/null https://example.com 2>/dev/null; then
    record "network" "PASS" "network:https-tcp443" "bounded HTTPS request succeeded; TCP/TLS path works"
  else record "network" "WARNING" "network:https-tcp443" "bounded HTTPS probe failed"; fi
else record "network" "SKIPPED" "network:https-tcp443" "curl unavailable"; fi

if has ss; then
  LISTEN_TCP="$(ss -H -ltn 2>/dev/null | awk 'END {print NR+0}')"
  LISTEN_UDP="$(ss -H -lun 2>/dev/null | awk 'END {print NR+0}')"
  record "network" "PASS" "network:listeners" "local listening sockets: TCP=$LISTEN_TCP UDP=$LISTEN_UDP"
else record "network" "SKIPPED" "network:listeners" "ss unavailable"; fi
record "network" "WARNING" "network:udp443" "UDP reachability cannot be established reliably by a local listener inventory; verify with provider/network-side test"
record "network" "WARNING" "network:dns-leak" "server-side resolver probe does not prove client DNS privacy; test from each client"
record "network" "WARNING" "network:ipv6-leak" "server address inventory does not prove tunnel/client IPv6 routing; test full-tunnel behavior on clients"

# 4. Firewall aggregation. Conservative evidence model; no backend is modified.
section "4. Firewall"
FW_TOOLING=false FW_NEEDS_ROOT=false FW_UNKNOWN_STATE=false FW_UNKNOWN_POLICY=false FW_CONFLICT=false FW_RESTRICTIVE=false FW_RUNNING=false FW_RULESET=false
FW_IPV6_POLICY_CONFIRMED=false
FW_DETAILS=()

if has ufw; then
  FW_TOOLING=true
  UFW_OUT="$(ufw status verbose 2>&1)"; UFW_RC=$?
  if printf '%s' "$UFW_OUT" | grep -Eqi 'permission denied|must be run as root|not permitted'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("ufw=needs-root")
  elif ((UFW_RC!=0)); then FW_UNKNOWN_STATE=true; FW_DETAILS+=("ufw=unknown-state")
  elif printf '%s' "$UFW_OUT" | grep -Eqi '^Status: active'; then
    FW_RUNNING=true
    if printf '%s' "$UFW_OUT" | grep -Eqi 'Default: deny \(incoming\)'; then
      UFW_IPV6_CONFIG="$(root_path /etc/default/ufw)"
      if [[ -r "$UFW_IPV6_CONFIG" ]] && grep -qx 'IPV6=yes' "$UFW_IPV6_CONFIG"; then
        FW_RESTRICTIVE=true; FW_IPV6_POLICY_CONFIRMED=true; FW_DETAILS+=("ufw=active-default-deny-incoming-ipv6-enabled")
      else
        FW_RESTRICTIVE=true; FW_UNKNOWN_POLICY=true; FW_DETAILS+=("ufw=active-default-deny-ipv6-config-unverified-or-disabled")
      fi
    elif printf '%s' "$UFW_OUT" | grep -Eqi 'Default: allow \(incoming\)'; then FW_CONFLICT=true; FW_DETAILS+=("ufw=active-default-allow-incoming")
    else FW_UNKNOWN_POLICY=true; FW_DETAILS+=("ufw=active-policy-unknown"); fi
  elif printf '%s' "$UFW_OUT" | grep -Eqi '^Status: inactive'; then FW_DETAILS+=("ufw=inactive")
  else FW_UNKNOWN_STATE=true; FW_DETAILS+=("ufw=unrecognized"); fi
fi

if has firewall-cmd; then
  FW_TOOLING=true
  FC_OUT="$(firewall-cmd --state 2>&1)"; FC_RC=$?
  if printf '%s' "$FC_OUT" | grep -Eqi 'permission denied|not authorized'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("firewalld=needs-root")
  elif ((FC_RC!=0)); then
    if printf '%s' "$FC_OUT" | grep -Eqi 'not running|not active'; then FW_DETAILS+=("firewalld=inactive")
    else FW_UNKNOWN_STATE=true; FW_DETAILS+=("firewalld=unknown-state"); fi
  elif [[ "$FC_OUT" == *running* ]]; then FW_RUNNING=true; FW_UNKNOWN_POLICY=true; FW_DETAILS+=("firewalld=running-zone-policy-not-fully-parsed")
  else FW_UNKNOWN_STATE=true; FW_DETAILS+=("firewalld=unrecognized"); fi
fi

if has nft; then
  FW_TOOLING=true
  NFT_OUT="$(nft list ruleset 2>&1)"; NFT_RC=$?
  if printf '%s' "$NFT_OUT" | grep -Eqi 'permission denied|operation not permitted'; then FW_NEEDS_ROOT=true; FW_DETAILS+=("nft=needs-root")
  elif ((NFT_RC!=0)); then FW_UNKNOWN_STATE=true; FW_DETAILS+=("nft=unknown-state")
  elif [[ -n "$NFT_OUT" ]]; then
    FW_RULESET=true
    # Three-state text parser for visible base chains with hook input.
    # Braces inside quoted strings are a known limitation; this is not full nft semantics.
    NFT_PARSE="$(printf '%s\n' "$NFT_OUT" | awk '
      BEGIN { in_chain=0; depth=0; input_count=0; drop_count=0; accept_count=0; partial_count=0; failed=0 }
      {
        line=$0
        if (!in_chain && index(line, "chain ") > 0 && index(line, "{") > 0) {
          in_chain=1; depth=1; has_input=0; policy=""; unreviewed_verdict=0; next
        }
        if (in_chain) {
          opens=gsub(/[{]/, "{", line)
          closes=gsub(/[}]/, "}", line)
          if (index(line, "hook input") > 0) has_input=1
          if (index(line, "policy drop") > 0) policy="drop"
          else if (index(line, "policy reject") > 0) policy="reject"
          else if (index(line, "policy accept") > 0) policy="accept"
          # Default policy alone is not enough to prove a base chain restrictive.
          # Verdict accepts and control-flow to other chains need semantic evaluation.
          if (line ~ /(^|[;[:space:]])(accept|jump|goto|vmap|queue|return)([;[:space:]]|$)/) unreviewed_verdict=1
          depth += opens - closes
          if (depth < 0) failed=1
          if (depth == 0) {
            if (has_input) {
              input_count++
              if ((policy=="drop" || policy=="reject") && !unreviewed_verdict) drop_count++
              else if (policy=="accept") accept_count++
              else partial_count++
            }
            in_chain=0
          }
        }
      }
      END {
        if (failed || in_chain) print "parse-failed|" input_count "|" drop_count "|" accept_count "|" partial_count
        else if (input_count==0 || partial_count>0) print "parsed-partially|" input_count "|" drop_count "|" accept_count "|" partial_count
        else print "parsed-completely|" input_count "|" drop_count "|" accept_count "|" partial_count
      }
    ')"
    IFS='|' read -r NFT_PARSE_STATE NFT_INPUT_COUNT NFT_DROP_COUNT NFT_ACCEPT_COUNT NFT_PARTIAL_COUNT <<< "$NFT_PARSE"
    # Until every nftables family, referenced chain, set/map and packet path
    # is semantically evaluated, a non-empty ruleset is never sufficient for PASS.
    # The parser below remains diagnostic only.
    FW_UNKNOWN_POLICY=true
    FW_DETAILS+=("nft=non-empty-ruleset-semantic-analysis-not-implemented")
    case "$NFT_PARSE_STATE" in
      parsed-completely)
        if ((NFT_INPUT_COUNT>0 && NFT_DROP_COUNT==NFT_INPUT_COUNT && NFT_ACCEPT_COUNT==0)); then
          FW_RESTRICTIVE=true; FW_DETAILS+=("nft=parsed-completely-all-input-chains-restrictive")
        elif ((NFT_ACCEPT_COUNT>0 && NFT_DROP_COUNT>0)); then
          FW_CONFLICT=true; FW_DETAILS+=("nft=parsed-completely-mixed-input-policies")
        elif ((NFT_ACCEPT_COUNT>0)); then
          FW_CONFLICT=true; FW_DETAILS+=("nft=parsed-completely-input-accept-policy")
        else
          FW_UNKNOWN_POLICY=true; FW_DETAILS+=("nft=parsed-completely-no-restrictive-input-policy")
        fi
        ;;
      parsed-partially)
        FW_UNKNOWN_POLICY=true; FW_DETAILS+=("nft=parsed-partially-input-chain-policy-unknown; chains=$NFT_INPUT_COUNT; drop=$NFT_DROP_COUNT; accept=$NFT_ACCEPT_COUNT; partial=$NFT_PARTIAL_COUNT")
        ;;
      *)
        FW_UNKNOWN_STATE=true; FW_DETAILS+=("nft=parse-failed")
        ;;
    esac
  else FW_DETAILS+=("nft=empty-ruleset"); fi
fi

for cmd in iptables ip6tables; do
  if has "$cmd"; then
    FW_TOOLING=true
    IPT_OUT="$("$cmd" -S INPUT 2>&1)"; IPT_RC=$?
    if printf '%s' "$IPT_OUT" | grep -Eqi 'permission denied|must be root|operation not permitted'; then
      FW_NEEDS_ROOT=true; FW_DETAILS+=("$cmd=needs-root")
    elif ((IPT_RC!=0)); then
      FW_UNKNOWN_STATE=true; FW_DETAILS+=("$cmd=unknown-state")
    elif printf '%s\n' "$IPT_OUT" | grep -Eq '^-P INPUT DROP$'; then
      if printf '%s\n' "$IPT_OUT" | grep -Eq '^-A INPUT([[:space:]]|$)'; then
        FW_UNKNOWN_POLICY=true; FW_DETAILS+=("$cmd=INPUT-DROP-rules-not-semantically-reviewed")
      else
        FW_RESTRICTIVE=true; FW_DETAILS+=("$cmd=INPUT-DROP-no-rules-observed")
        [[ "$cmd" == ip6tables ]] && FW_IPV6_POLICY_CONFIRMED=true
      fi
    elif printf '%s\n' "$IPT_OUT" | grep -Eq '^-P INPUT ACCEPT$'; then
      FW_CONFLICT=true; FW_DETAILS+=("$cmd=INPUT-ACCEPT")
    else
      FW_UNKNOWN_POLICY=true; FW_DETAILS+=("$cmd=INPUT-policy-unknown")
    fi
  fi
done

# Active IPv6 needs explicit IPv6 firewall evidence; IPv4-only evidence is insufficient.
if [[ -n "${ADDR6:-}" || "${ROUTE6:-}" =~ ^default([[:space:]]|$) ]]; then
  if [[ "$FW_IPV6_POLICY_CONFIRMED" != true ]]; then
    FW_UNKNOWN_POLICY=true
    FW_DETAILS+=("ipv6=active-but-no-explicit-ipv6-firewall-evidence")
  fi
fi

FW_SUMMARY="${FW_DETAILS[*]:-no-firewall-tool-detected}"
if [[ "$FW_TOOLING" == false ]]; then record "firewall" "WARNING" "fw:effective" "no supported firewall inspection tool found"
elif [[ "$FW_NEEDS_ROOT" == true && "$FW_RESTRICTIVE" == false && "$FW_RUNNING" == false && "$FW_RULESET" == false ]]; then record "firewall" "SKIPPED" "fw:effective" "all available backend evidence requires root; $FW_SUMMARY"
elif [[ "$FW_UNKNOWN_STATE" == true ]]; then record "firewall" "WARNING" "fw:effective" "backend state could not be established; $FW_SUMMARY"
elif [[ "$FW_UNKNOWN_POLICY" == true ]]; then record "firewall" "WARNING" "fw:effective" "active/present backend policy is not fully understood; $FW_SUMMARY"
elif [[ "$FW_CONFLICT" == true ]]; then record "firewall" "WARNING" "fw:effective" "potential permissive or conflicting backend policy; $FW_SUMMARY"
elif [[ "$FW_NEEDS_ROOT" == true ]]; then record "firewall" "WARNING" "fw:effective" "one or more backends could not be inspected with current privileges; $FW_SUMMARY"
elif [[ "$FW_RESTRICTIVE" == true ]]; then record "firewall" "PASS" "fw:effective" "restrictive policy evidence observed; not proof of complete packet-path security; $FW_SUMMARY"
elif [[ "$FW_RUNNING" == true || "$FW_RULESET" == true ]]; then record "firewall" "WARNING" "fw:effective" "firewall present/running but restrictive policy not established; $FW_SUMMARY"
else record "firewall" "WARNING" "fw:effective" "no restrictive active policy established; $FW_SUMMARY"; fi

# 5. SSH, active services and listening sockets.
section "5. Services and SSH"
if has ss; then
  PORTS="$(ss -H -ltn 2>/dev/null | awk '{print $4}' | paste -sd ',' -)"
  record "services" "PASS" "services:tcp-listeners" "TCP listening endpoints=${PORTS:-none}"
else record "services" "SKIPPED" "services:tcp-listeners" "ss unavailable"; fi

SSHD_CONFIG="$(root_path /etc/ssh/sshd_config)"
if [[ -f "$SSHD_CONFIG" ]]; then
  if has stat; then
    SSH_META="$(stat -c '%a:%u:%g' "$SSHD_CONFIG" 2>/dev/null || true)"
    SSH_MODE="${SSH_META%%:*}"; SSH_OWNER="$(printf '%s' "$SSH_META" | cut -d: -f2)"
    if [[ "$SSH_OWNER" == 0 && "$SSH_MODE" =~ ^[0-7]{3,4}$ ]] && (( (8#$SSH_MODE & 0022) == 0 )); then
      record "services" "PASS" "ssh:config-permissions" "sshd_config root-owned and not group/world writable (mode=$SSH_MODE; 0644 is acceptable)"
    else record "services" "WARNING" "ssh:config-permissions" "sshd_config ownership/mode needs review (metadata=$SSH_META)"; fi
  else record "services" "SKIPPED" "ssh:config-permissions" "stat unavailable"; fi
  if has sshd && is_root; then
    if sshd -t -f "$SSHD_CONFIG" >/dev/null 2>&1; then
      record "services" "PASS" "ssh:config-syntax" "sshd configuration syntax valid"
    else
      record "services" "WARNING" "ssh:config-syntax" "sshd -t reported configuration errors"
    fi
  else record "services" "SKIPPED" "ssh:config-syntax" "sshd unavailable or root required"; fi
else record "services" "WARNING" "ssh:config" "sshd_config not found; SSH may be absent or configured elsewhere"; fi

if has systemctl && [[ -d "$(root_path /run/systemd/system)" ]]; then
  RUNNING_SERVICES="$(systemctl list-units --type=service --state=running --no-legend --no-pager 2>/dev/null | awk 'END {print NR+0}')"
  record "services" "PASS" "services:running-count" "systemd running service count=$RUNNING_SERVICES"
else record "services" "SKIPPED" "services:running-count" "systemd runtime unavailable"; fi

# 6. Updates. Simulation only; no apt update/install/upgrade is performed.
section "6. Updates"
if [[ "$OS_ID" == ubuntu || "$OS_ID" == debian ]]; then
  LIST_DIR="$(root_path /var/lib/apt/lists)"
  NOW="$(date +%s 2>/dev/null || printf 0)"
  LATEST=0
  if [[ -d "$LIST_DIR" ]] && has find; then
    while IFS= read -r mt; do [[ "$mt" =~ ^[0-9]+$ ]] && ((mt>LATEST)) && LATEST=$mt; done < <(find "$LIST_DIR" -maxdepth 1 -type f -name '*Packages*' -printf '%T@\n' 2>/dev/null | awk '{printf "%d\n",$1}')
  fi
  if ((LATEST==0 || NOW==0)); then INDEX_FRESH="unknown"
  elif ((LATEST>NOW+300)); then INDEX_FRESH="unknown(clock-skew)"
  elif ((NOW-LATEST<=604800)); then INDEX_FRESH="fresh-estimate"
  elif ((NOW-LATEST<=1209600)); then INDEX_FRESH="aging-estimate"
  else INDEX_FRESH="stale-estimate"; fi

  if has apt-get; then
    APT_SIM="$(apt-get -s -o Debug::NoLocking=1 upgrade 2>&1)"; APT_RC=$?
    if ((APT_RC!=0)); then record "updates" "SKIPPED" "updates:apt-simulation" "apt-get simulation failed; index=$INDEX_FRESH"
    elif printf '%s\n' "$APT_SIM" | grep -Eq '^[0-9]+ upgraded, [0-9]+ newly installed'; then
      UPGRADES="$(printf '%s\n' "$APT_SIM" | awk '/^[0-9]+ upgraded, [0-9]+ newly installed/ {print $1;exit}')"
      if [[ "$UPGRADES" =~ ^[0-9]+$ ]] && ((UPGRADES>0)); then record "updates" "WARNING" "updates:apt-simulation" "$UPGRADES package upgrade(s) indicated by simulation; index=$INDEX_FRESH"
      elif [[ "$INDEX_FRESH" == fresh-estimate ]]; then record "updates" "WARNING" "updates:apt-simulation" "no upgrade count indicated; simulation is not a full security audit; index=$INDEX_FRESH"
      else record "updates" "WARNING" "updates:apt-simulation" "no upgrade count indicated but package index freshness is $INDEX_FRESH"; fi
    else record "updates" "WARNING" "updates:apt-simulation" "simulation output not recognized; index=$INDEX_FRESH"; fi
  else record "updates" "SKIPPED" "updates:apt-simulation" "apt-get unavailable; index=$INDEX_FRESH"; fi

  # Do not invoke unattended-upgrade: even dry-run behavior may write logs
  # on some package-manager versions. Strict read-only mode reports this gate
  # as unverified rather than risking a filesystem mutation.
  record "updates" "SKIPPED" "updates:unattended-policy" "not executed under strict read-only contract; unattended policy remains unverified"
else
  record "updates" "SKIPPED" "updates:apt-simulation" "APT checks apply only to verified Debian/Ubuntu family"
  record "updates" "SKIPPED" "updates:unattended-policy" "APT checks apply only to verified Debian/Ubuntu family"
fi

# 7. Sensitive path permissions. No file contents or key material are read.
section "7. Permissions"
check_sensitive_path() {
  local path="$1" expected="$2" label="$3" meta mode uid
  local full; full="$(root_path "$path")"
  if [[ ! -e "$full" && ! -L "$full" ]]; then record "permissions" "SKIPPED" "$label" "path absent: $path"; return; fi
  if [[ -L "$full" ]]; then record "permissions" "WARNING" "$label" "sensitive path is a symlink: $path"; return; fi
  if ! has stat; then record "permissions" "SKIPPED" "$label" "stat unavailable"; return; fi
  meta="$(stat -c '%a:%u' "$full" 2>/dev/null || true)"
  mode="${meta%%:*}"; uid="${meta##*:}"
  if [[ "$uid" != 0 || ! "$mode" =~ ^[0-7]{3,4}$ ]]; then record "permissions" "WARNING" "$label" "owner/mode could not be validated (metadata=$meta)"
  elif (( (8#$mode & expected) != 0 )); then record "permissions" "WARNING" "$label" "permissions too broad for $path (mode=$mode)"
  else record "permissions" "PASS" "$label" "root-owned and restrictive mode=$mode"; fi
}
if is_root; then
  check_sensitive_path /etc/ssh/ssh_host_ed25519_key 0077 "permissions:ssh-host-private-key"
  check_sensitive_path /etc/ssh/ssh_host_rsa_key 0077 "permissions:ssh-host-private-key-rsa"
  check_sensitive_path /root/.ssh 0077 "permissions:root-ssh-directory"
  check_sensitive_path /etc/wireguard 0077 "permissions:wireguard-directory"
else
  for label in ssh-host-private-key ssh-host-private-key-rsa root-ssh-directory wireguard-directory; do record "permissions" "SKIPPED" "permissions:$label" "root required to validate protected path ownership and modes"; done
fi

# 8. Verdict. READY is deliberately withheld until integration and test gates are complete.
section "8. Final"
FINAL_STATUS="READY"
if ((CRITICAL_FAILURES>0)); then FINAL_STATUS="NOT_READY"
elif ((WARNINGS>0 || SKIPPED_COUNT>0)); then FINAL_STATUS="READY_WITH_WARNINGS"; fi
# This development build is not yet a release candidate, regardless of host evidence.
FINAL_STATUS="NOT_READY"
printf 'Records: %s | BLOCKED=%s WARNING=%s SKIPPED=%s\n' "${#R_ID[@]}" "$BLOCKED_COUNT" "$WARNINGS" "$SKIPPED_COUNT" >&2
printf 'FINAL STATUS: %s\n' "$FINAL_STATUS" >&2
printf 'Development gate: NOT_READY until isolated harness, complete parser review, and clean Ubuntu VM validation pass.\n' >&2

if [[ "$MODE" == "--json" ]]; then
  if has python3; then
    python3 -c 'import json,sys
status=sys.argv[1]; blocked=int(sys.argv[2]); n=int(sys.argv[3]); a=sys.argv[4:]; p=a[:n]; s=a[n:2*n]; ids=a[2*n:3*n]; d=a[3*n:4*n]
print(json.dumps({"version":"0.2.0-dev","final_status":status,"critical_failures":blocked,"results":[{"phase":p[i],"status":s[i],"id":ids[i],"detail":d[i]} for i in range(n)]},ensure_ascii=False))' "$FINAL_STATUS" "$CRITICAL_FAILURES" "${#R_ID[@]}" "${R_PHASE[@]}" "${R_STATUS[@]}" "${R_ID[@]}" "${R_DETAIL[@]}"
  else printf '{"version":"0.2.0-dev","final_status":"NOT_READY","error":"python3 unavailable"}\n'; fi
fi
exit 2
