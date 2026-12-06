#!/usr/bin/env bash
# Offline, isolated regression harness for WOW Preflight.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/wow-preflight-audit.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
STUB="$TMP/bin"
UTIL="$TMP/util"
FS="$TMP/rootfs"
mkdir -p "$STUB" "$UTIL" "$FS/etc/ssh" "$FS/etc/default" "$FS/proc" "$FS/run/systemd/system" "$FS/var/lib/apt/lists"
printf 'IPV6=yes\n' > "$FS/etc/default/ufw"
cat > "$FS/etc/os-release" <<'EOF'
ID=ubuntu
VERSION_ID="24.04"
EOF
cat > "$FS/proc/meminfo" <<'EOF'
MemTotal:       2097152 kB
MemAvailable:   1048576 kB
EOF
touch "$FS/etc/ssh/sshd_config"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$*"; }

bash -n "$SCRIPT" || fail "bash -n"
pass "bash syntax"

cat > "$STUB/id" <<'EOF'
#!/bin/sh
[ "$1" = -u ] || exit 2
printf '%s\n' "${STUB_EUID:-1000}"
EOF
cat > "$STUB/uname" <<'EOF'
#!/bin/sh
[ "$1" = -m ] || exit 2
echo x86_64
EOF
cat > "$STUB/nproc" <<'EOF'
#!/bin/sh
echo 2
EOF
cat > "$STUB/df" <<'EOF'
#!/bin/sh
printf '%s\n' 'Filesystem 1024-blocks Used Available Capacity Mounted on' 'fixture 20000 1000 19000 5% /'
EOF
cat > "$STUB/free" <<'EOF'
#!/bin/sh
printf '%s\n' '               total        used        free      shared  buff/cache   available' 'Mem: 1000000 1000 999000 0 0 999000' 'Swap: 0 0 0'
EOF
for util in awk sed grep paste cut tr head find cat python3 bash; do
  target="$(command -v "$util")"
  [ -n "$target" ] || fail "required harness utility unavailable: $util"
  ln -s "$target" "$UTIL/$util"
done

cat > "$STUB/systemctl" <<'EOF'
#!/bin/sh
case "$1" in
  is-system-running)
    case "${STUB_SYSTEMD_STATE:-running}" in
      degraded) echo degraded; exit 1 ;;
      starting) echo starting; exit 2 ;;
      initializing) echo initializing; exit 2 ;;
      stopping) echo stopping; exit 4 ;;
      maintenance) echo maintenance; exit 1 ;;
      offline) echo offline; exit 5 ;;
      unknown) echo unknown; exit 6 ;;
      multiline) printf 'running\nunknown\n'; exit 0 ;;
      running_bad_rc) echo running; exit 1 ;;
      *) echo running; exit 0 ;;
    esac ;;
  list-units) printf 'ssh.service loaded active running OpenSSH\n'; exit 0 ;;
  *) exit 0 ;;
esac
EOF
cat > "$STUB/ip" <<'EOF'
#!/bin/sh
case "$*" in
  *'-4 -o addr show scope global'*)
    [ "${STUB_IPV4_ADDR:-1}" = 0 ] || echo "2: eth0 inet ${STUB_IPV4_VALUE:-192.0.2.10}/24 scope global eth0" ;;
  *'-6 -o addr show scope global'*)
    [ "${STUB_IPV6_ADDR:-0}" = 1 ] && echo '3: eth0 inet6 2001:db8::10/64 scope global' ;;
  *'-4 route show default'*)
    case "${STUB_IPV4_ROUTE:-default}" in
      default) echo 'default via 192.0.2.1 dev eth0' ;;
      malformed) echo 'permission denied' ;;
      absent) ;;
    esac ;;
  *'-6 route show default'*)
    case "${STUB_IPV6_ROUTE:-absent}" in
      default) echo 'default via 2001:db8::1 dev eth0' ;;
      malformed) echo 'route query failed' ;;
      absent) ;;
    esac ;;
esac
EOF
cat > "$STUB/getent" <<'EOF'
#!/bin/sh
[ "${STUB_DNS_FAIL:-0}" = 1 ] && exit 2
if [ "${STUB_DNS_MODE:-valid}" = malformed ]; then
  echo 'resolver returned an invalid address'
else
  echo '93.184.216.34 STREAM example.com'
fi
exit 0
EOF
cat > "$STUB/curl" <<'EOF'
#!/bin/sh
[ "${STUB_HTTPS_FAIL:-0}" = 1 ] && exit 22
exit 0
EOF
cat > "$STUB/ss" <<'EOF'
#!/bin/sh
case "$*" in *-ltn*) echo 'LISTEN 0 128 0.0.0.0:22 0.0.0.0:*' ;; *-lun*) ;; esac
EOF
cat > "$STUB/ufw" <<'EOF'
#!/bin/sh
if [ "${STUB_UFW_MODE:-deny}" = inactive ]; then
  echo "Status: inactive"
elif [ "${STUB_UFW_MODE:-deny}" = allow ]; then
  echo 'Status: active'
  echo 'Default: allow (incoming), allow (outgoing), disabled (routed)'
elif [ "${STUB_UFW_MODE:-deny}" = allow-rule ]; then
  echo 'Status: active'
  echo 'Default: deny (incoming), allow (outgoing), disabled (routed)'
  echo '22/tcp ALLOW IN Anywhere'
else
  echo 'Status: active'
  echo 'Default: deny (incoming), allow (outgoing), disabled (routed)'
fi
EOF
cat > "$STUB/firewall-cmd" <<'EOF'
#!/bin/sh
case "${STUB_FIREWALLD_MODE:-inactive}" in
  running) echo 'running'; exit 0 ;;
  unknown) echo 'firewalld state query failed unexpectedly' >&2; exit 2 ;;
  *) echo 'not running' >&2; exit 1 ;;
esac
EOF
cat > "$STUB/nft" <<'EOF'
#!/bin/sh
if [ "${STUB_NFT_MODE:-permission}" = drop ]; then
  cat <<'RULES'
table inet filter {
 chain input {
  type filter hook input priority filter; policy drop;
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = multi_drop ]; then
  cat <<'RULES'
table inet filter {
 chain input {
  type filter hook input priority filter; policy drop;
 }
 chain input_extra {
  type filter hook input priority 10; policy drop;
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = mixed ]; then
  cat <<'RULES'
table inet filter {
 chain input {
  type filter hook input priority filter; policy drop;
 }
 chain input_extra {
  type filter hook input priority 10; policy accept;
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = partial ]; then
  cat <<'RULES'
table inet filter {
 chain input {
  type filter hook input priority filter;
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = broken ]; then
  printf 'table inet filter {\\n chain input {\\n type filter hook input priority filter; policy drop;\\n'
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = accept_rule ]; then
  cat <<'RULES'
table inet filter {
 chain input {
  type filter hook input priority filter; policy drop;
  tcp dport 443 accept
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = no_input ]; then
  cat <<'RULES'
table inet filter {
 chain forward {
  type filter hook forward priority filter; policy drop;
 }
}
RULES
  exit 0
elif [ "${STUB_NFT_MODE:-permission}" = unknown ]; then
  echo 'unexpected backend inspection error' >&2
  exit 2
fi
echo 'Operation not permitted' >&2
exit 1
EOF
for cmd in iptables ip6tables; do
cat > "$STUB/$cmd" <<'EOF'
#!/bin/sh
case "${STUB_IPTABLES_MODE:-permission}" in
  drop) echo '-P INPUT DROP'; exit 0 ;;
  drop_rules) printf '%s\n' '-P INPUT DROP' '-A INPUT -j ACCEPT'; exit 0 ;;
  accept) echo '-P INPUT ACCEPT'; exit 0 ;;
  *) echo 'Permission denied (you must be root)' >&2; exit 1 ;;
esac
EOF
done
cat > "$STUB/apt-get" <<'EOF'
#!/bin/sh
if [ "${STUB_APT_FAIL:-0}" = 1 ]; then
  echo 'E: simulated apt failure' >&2
  exit 100
fi
printf '%s\n' "${STUB_APT_LINE:-0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.}"
exit 0
EOF
cat > "$STUB/date" <<'EOF'
#!/bin/sh
[ "$1" = +%s ] || exit 2
printf '%s\n' "${STUB_NOW:-2000000000}"
EOF
cat > "$STUB/sshd" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$STUB"/*

# All runs occur against a temporary fixture root and command stubs.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=degraded PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/out.json" 2>"$TMP/out.log"
RC=$?
set -e
[[ "$RC" -eq 2 ]] || fail "development build must return exit 2, got $RC"
python3 - "$TMP/out.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
assert d["final_status"]=="NOT_READY", d
ids={x["id"]:x for x in d["results"]}
assert ids["critical:systemd"]["status"]=="WARNING", ids["critical:systemd"]
assert "degraded" in ids["critical:systemd"]["detail"]
assert ids["network:ipv4-address"]["status"]=="PASS", ids["network:ipv4-address"]
assert "global-scope IPv4" in ids["network:ipv4-address"]["detail"]
assert "reachability not proven" in ids["network:ipv4-address"]["detail"]
assert ids["network:public-inbound-reachability"]["status"]=="WARNING"
assert "external host" in ids["network:public-inbound-reachability"]["detail"]
assert "system:memory" in ids
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert ids["updates:unattended-policy"]["status"]=="SKIPPED"
print("PASS: JSON schema, Systemd degraded state, independent inventory, firewall needs-root aggregation, updates read-only gate")
PY

# Human mode must render a readable report and keep JSON stdout separate.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running PATH="$STUB:$UTIL" bash "$SCRIPT" --human >"$TMP/human.stdout" 2>"$TMP/human.stderr"
HUMAN_RC=$?
set -e
[[ "$HUMAN_RC" -eq 2 ]] || fail "human mode must retain development exit 2"
[[ ! -s "$TMP/human.stdout" ]] || fail "human mode unexpectedly wrote structured output to stdout"
grep -q 'WOW Preflight Audit 0.2.0-dev' "$TMP/human.stderr" || fail "human report title missing"
grep -q 'network:public-inbound-reachability' "$TMP/human.stderr" || fail "human report omitted inbound reachability warning"
grep -q 'FINAL STATUS: NOT_READY' "$TMP/human.stderr" || fail "human report did not preserve NOT_READY gate"
grep -q 'Records: 31' "$TMP/human.stderr" || fail "human report record count is incorrect"
pass "human report output and NOT_READY gate"

# Systemd output must be exactly one state token; all known states are classified.
for state in multiline running_bad_rc degraded unknown starting stopping initializing maintenance offline; do
  set +e
  STUB_SYSTEMD_STATE="$state" WOW_AUDIT_ROOT="$FS" PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/systemd-$state.json" 2>"$TMP/systemd-$state.log"
  SD_RC=$?
  set -e
  [[ "$SD_RC" -eq 2 ]] || fail "systemd $state fixture must retain development exit 2"
  python3 - "$TMP/systemd-$state.json" "$state" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
state=sys.argv[2]
expected="BLOCKED" if state=="offline" else "WARNING"
assert ids["critical:systemd"]["status"]==expected, ids["critical:systemd"]
print(f"PASS: systemd {state} classified as {expected}")
PY
done

# A missing systemd runtime directory must never be treated as a healthy host.
FS_NO_SYSTEMD="$TMP/no-systemd-rootfs"
cp -a "$FS" "$FS_NO_SYSTEMD"
rm -rf "$FS_NO_SYSTEMD/run/systemd/system"
set +e
WOW_AUDIT_ROOT="$FS_NO_SYSTEMD" PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/systemd-no-runtime.json" 2>"$TMP/systemd-no-runtime.log"
SD_RC=$?
set -e
[[ "$SD_RC" -eq 2 ]] || fail "missing systemd runtime fixture must retain development exit 2"
python3 - "$TMP/systemd-no-runtime.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["critical:systemd"]["status"]=="BLOCKED", ids["critical:systemd"]
print("PASS: missing systemd runtime directory is BLOCKED")
PY

# A private RFC1918 address with global scope is not proof of public reachability.
set +e
STUB_IPV4_VALUE=10.20.30.40 STUB_SYSTEMD_STATE=running WOW_AUDIT_ROOT="$FS" PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/ipv4-private-scope.json" 2>"$TMP/ipv4-private-scope.log"
IPV4_PRIVATE_RC=$?
set -e
[[ "$IPV4_PRIVATE_RC" -eq 2 ]] || fail "private global-scope IPv4 fixture must retain development exit 2"
python3 - "$TMP/ipv4-private-scope.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
detail=ids["network:ipv4-address"]["detail"]
assert ids["network:ipv4-address"]["status"]=="PASS", ids["network:ipv4-address"]
assert "10.20.30.40/24" in detail and "reachability not proven" in detail, detail
assert "public IPv4" not in detail, detail
print("PASS: private global-scope IPv4 is not represented as public reachability")
PY

# Critical failures must not abort independent inventory.
grep -q 'critical:root' "$TMP/out.log" || fail "root gate record missing"
grep -q 'system:memory' "$TMP/out.log" || fail "memory inventory did not continue after critical gate"
pass "critical gate does not abort independent checks"

# Static read-only contract scan: reject common package, service, firewall,
# routing, account, key-generation, and filesystem mutation command forms.
scan_mutations() {
  local source="$1"
  local pattern='(^|[;&|[:space:]])(apt-get|apt)[[:space:]]+(install|update|upgrade|full-upgrade|dist-upgrade|autoremove|autoclean)([[:space:]]|$)|(^|[;&|[:space:]])systemctl[[:space:]].*(start|stop|restart|reload|enable|disable|mask|unmask|daemon-reload|set-property)([[:space:]]|$)|(^|[;&|[:space:]])ufw[[:space:]].*(allow|deny|delete|insert|route)([[:space:]]|$)|(^|[;&|[:space:]])nft[[:space:]]+(-f|.*[[:space:]](add|insert|delete|flush|replace|create|destroy|rename|reset)([[:space:]]|$))|(^|[;&|[:space:]])(iptables|ip6tables)(-restore)?[[:space:]].*(-A|-I|-D|-F|-P|-R|-N|-X)([[:space:]]|$)|(^|[;&|[:space:]])ip[[:space:]]+(addr|address|route|rule|link)[[:space:]].*(add|delete|replace|flush|set)([[:space:]]|$)|(^|[;&|[:space:]])sysctl[[:space:]]+-w([[:space:]]|$)|(^|[;&|[:space:]])(chmod|chown|useradd|usermod|passwd|ssh-keygen|mkdir|touch|rm|mv|cp|install|tee|truncate|dd)[[:space:]]|(^|[;&|[:space:]])wg[[:space:]]+genkey([[:space:]]|$)|(^|[;&|[:space:]])sed[[:space:]]+-i([[:space:]]|$)|curl[^\n]*\|[[:space:]]*(sh|bash)'
  grep -nE "$pattern" <(sed '/^[[:space:]]*#/d' "$source")
}
if scan_mutations "$SCRIPT"; then
  fail "potential mutating command pattern found"
fi
pass "static mutation-pattern scan"

# Prove the scanner catches representative route and package mutations.
cat > "$TMP/mutating-fixture.sh" <<'EOF'
#!/bin/bash
ip route add blackhole 192.0.2.0/24
apt-get install -y example-package
EOF
if scan_mutations "$TMP/mutating-fixture.sh" >/dev/null; then
  pass "static mutation scanner detects route and package writes"
else
  fail "static mutation scanner missed representative mutating commands"
fi

# Updates gate: a clean-looking simulation is still not a security PASS.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_APT_LINE='0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.' PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/apt-none.json" 2>"$TMP/apt-none.log"
APT_NONE_RC=$?
set -e
[[ "$APT_NONE_RC" -eq 2 ]] || fail "no-upgrade APT fixture must retain development exit 2"
python3 - "$TMP/apt-none.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["updates:apt-simulation"]["status"]=="WARNING", ids["updates:apt-simulation"]
assert "index freshness is unknown" in ids["updates:apt-simulation"]["detail"], ids["updates:apt-simulation"]
print("PASS: zero-upgrade simulation does not claim a security PASS")
PY

# Unrecognized apt output must remain WARNING, not be interpreted as zero updates.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_APT_LINE='simulation output format changed' PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/apt-unknown.json" 2>"$TMP/apt-unknown.log"
APT_UNKNOWN_RC=$?
set -e
[[ "$APT_UNKNOWN_RC" -eq 2 ]] || fail "unrecognized APT output fixture must retain development exit 2"
python3 - "$TMP/apt-unknown.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["updates:apt-simulation"]["status"]=="WARNING", ids["updates:apt-simulation"]
assert "output not recognized" in ids["updates:apt-simulation"]["detail"], ids["updates:apt-simulation"]
print("PASS: unrecognized APT simulation output remains WARNING")
PY

# Failed apt simulation is SKIPPED and cannot be mistaken for a clean result.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_APT_FAIL=1 PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/apt-failed.json" 2>"$TMP/apt-failed.log"
APT_FAIL_RC=$?
set -e
[[ "$APT_FAIL_RC" -eq 2 ]] || fail "failed APT simulation fixture must retain development exit 2"
python3 - "$TMP/apt-failed.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["updates:apt-simulation"]["status"]=="SKIPPED", ids["updates:apt-simulation"]
assert "simulation failed" in ids["updates:apt-simulation"]["detail"], ids["updates:apt-simulation"]
print("PASS: failed APT simulation is SKIPPED")
PY

# Deterministic APT index timestamp classification boundaries.
# These assert current implementation behavior only; they do not define U1-U4.
check_index_state() {
  local label="$1" age="$2" expected="$3" fixture="$TMP/index-$1"
  cp -a "$FS" "$fixture"
  : > "$fixture/var/lib/apt/lists/test_Packages"
  touch -d "@$((2000000000-age))" "$fixture/var/lib/apt/lists/test_Packages"
  set +e
  STUB_NOW=2000000000 WOW_AUDIT_ROOT="$fixture" STUB_SYSTEMD_STATE=running PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/index-$label.json" 2>"$TMP/index-$label.log"
  local rc=$?
  set -e
  [[ "$rc" -eq 2 ]] || fail "index $label fixture must retain development exit 2"
  python3 - "$TMP/index-$label.json" "$expected" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
detail=ids["updates:apt-simulation"]["detail"]
assert sys.argv[2] in detail, (sys.argv[2], detail)
assert ids["updates:apt-simulation"]["status"]=="WARNING", ids["updates:apt-simulation"]
print("PASS: APT index timestamp classified as "+sys.argv[2])
PY
}
check_index_state "fresh-boundary" 604800 "fresh-estimate"
check_index_state "aging-boundary" 1209600 "aging-estimate"
check_index_state "stale" 1209601 "stale-estimate"
check_index_state "clock-skew" -301 "unknown(clock-skew)"

# A resolver process exiting zero without an IPv4 answer must not produce PASS.
set +e
STUB_DNS_MODE=malformed WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/dns-malformed.json" 2>"$TMP/dns-malformed.log"
DNS_BAD_RC=$?
set -e
[[ "$DNS_BAD_RC" -eq 2 ]] || fail "malformed DNS fixture must retain development exit 2"
python3 - "$TMP/dns-malformed.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["network:dns"]["status"]=="WARNING", ids["network:dns"]
assert "no recognizable IPv4" in ids["network:dns"]["detail"], ids["network:dns"]
print("PASS: malformed resolver output cannot produce DNS PASS")
PY

# Route/address edge cases: IPv6 present, IPv4 absent, and malformed route output.
set +e
STUB_IPV4_ADDR=0 STUB_IPV6_ADDR=1 STUB_IPV4_ROUTE=absent STUB_IPV6_ROUTE=default WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/route-v6.json" 2>"$TMP/route-v6.log"
ROUTE_V6_RC=$?
set -e
[[ "$ROUTE_V6_RC" -eq 2 ]] || fail "IPv6 route fixture must retain development exit 2"
python3 - "$TMP/route-v6.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["network:ipv4-address"]["status"]=="WARNING", ids["network:ipv4-address"]
assert ids["network:ipv4-route"]["status"]=="WARNING", ids["network:ipv4-route"]
assert ids["network:ipv6-address"]["status"]=="PASS", ids["network:ipv6-address"]
assert ids["network:ipv6-route"]["status"]=="PASS", ids["network:ipv6-route"]
print("PASS: IPv6 address/default route and absent IPv4 evidence are distinguished")
PY

set +e
STUB_IPV4_ROUTE=malformed STUB_IPV6_ROUTE=malformed WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running PATH="$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/route-malformed.json" 2>"$TMP/route-malformed.log"
ROUTE_BAD_RC=$?
set -e
[[ "$ROUTE_BAD_RC" -eq 2 ]] || fail "malformed route fixture must retain development exit 2"
python3 - "$TMP/route-malformed.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
for key in ("network:ipv4-route","network:ipv6-route"):
    assert ids[key]["status"]=="WARNING", ids[key]
    assert "not recognized" in ids[key]["detail"], ids[key]
print("PASS: malformed route output cannot produce a route PASS")
PY

# Root-mode fixture: fake effective UID and stat metadata only inside this test.
ROOT_STUB="$TMP/root-bin"
mkdir -p "$ROOT_STUB" "$FS/root/.ssh" "$FS/etc/wireguard"
touch "$FS/etc/ssh/ssh_host_ed25519_key" "$FS/etc/ssh/ssh_host_rsa_key"
cat > "$ROOT_STUB/id" <<'EOF'
#!/bin/sh
[ "$1" = -u ] && { echo 0; exit 0; }
exit 0
EOF
cat > "$ROOT_STUB/stat" <<'EOF'
#!/bin/sh
for path do :; done
if [ "${STUB_BAD_STAT:-0}" = 1 ]; then echo 'unparseable metadata'; exit 0; fi
case "$path" in
  */etc/ssh/sshd_config) echo '644:0:0' ;;
  */etc/ssh/ssh_host_ed25519_key|*/etc/ssh/ssh_host_rsa_key)
    if [ "${STUB_BAD_OWNER:-0}" = 1 ]; then echo '600:1000'
    elif [ "${STUB_BAD_PERMS:-0}" = 1 ]; then echo '644:0'
    else echo '600:0'; fi ;;
  */root/.ssh|*/etc/wireguard) echo '700:0' ;;
  *) echo "600:0" ;;
esac
EOF
chmod +x "$ROOT_STUB"/*

# UFW default-deny without explicit IPv6 enablement must not produce firewall PASS.
FS_UFW_NOIPV6="$TMP/ufw-no-ipv6-rootfs"
cp -a "$FS" "$FS_UFW_NOIPV6"
printf 'IPV6=no\n' > "$FS_UFW_NOIPV6/etc/default/ufw"
set +e
WOW_AUDIT_ROOT="$FS_UFW_NOIPV6" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/ufw-no-ipv6.json" 2>"$TMP/ufw-no-ipv6.log"
UFW_IPV6_RC=$?
set -e
[[ "$UFW_IPV6_RC" -eq 2 ]] || fail "UFW IPv6-disabled fixture must return development exit 2"
python3 - "$TMP/ufw-no-ipv6.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "ipv6-config-unverified-or-disabled" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: UFW default-deny with IPv6 disabled/unverified cannot produce firewall PASS")
PY

# Explicit UFW inbound ALLOW must override a default-deny summary.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_UFW_MODE=allow-rule STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/ufw-allow-rule.json" 2>"$TMP/ufw-allow-rule.log"
UFW_ALLOW_RULE_RC=$?
set -e
[[ "$UFW_ALLOW_RULE_RC" -eq 2 ]] || fail "UFW inbound ALLOW fixture must retain development exit 2"
python3 - "$TMP/ufw-allow-rule.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "ufw=active-inbound-allow-rules-not-semantically-reviewed" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: UFW default-deny with explicit inbound ALLOW cannot produce firewall PASS")
PY

# Active IPv6 with only IPv4 iptables evidence must remain WARNING.
STUB_NO_IPV6="$TMP/no-ipv6-backend-bin"
mkdir -p "$STUB_NO_IPV6"
for item in "$STUB"/*; do
  name="$(basename "$item")"
  case "$name" in ip6tables|ufw) continue ;; esac
  ln -s "$item" "$STUB_NO_IPV6/$name"
done
set +e
STUB_IPV6_ADDR=1 STUB_IPV6_ROUTE=default STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop WOW_AUDIT_ROOT="$FS" PATH="$ROOT_STUB:$STUB_NO_IPV6:$UTIL" bash "$SCRIPT" --json >"$TMP/ipv6-no-backend.json" 2>"$TMP/ipv6-no-backend.log"
IPV6_BACKEND_RC=$?
set -e
[[ "$IPV6_BACKEND_RC" -eq 2 ]] || fail "missing IPv6 firewall backend fixture must return development exit 2"
python3 - "$TMP/ipv6-no-backend.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "active-but-no-explicit-ipv6-firewall-evidence" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: active IPv6 with IPv4-only firewall evidence cannot produce firewall PASS")
PY

set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/root.json" 2>"$TMP/root.log"
ROOT_RC=$?
set -e
[[ "$ROOT_RC" -eq 2 ]] || fail "root fixture must return development exit 2, got $ROOT_RC"
python3 - "$TMP/root.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["critical:root"]["status"]=="PASS", ids["critical:root"]
assert ids["critical:systemd"]["status"]=="PASS", ids["critical:systemd"]
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "nft=non-empty-ruleset-semantic-analysis-not-implemented" in ids["fw:effective"]["detail"], ids["fw:effective"]
assert ids["ssh:config-permissions"]["status"]=="PASS", ids["ssh:config-permissions"]
for key in ("permissions:ssh-host-private-key","permissions:ssh-host-private-key-rsa","permissions:root-ssh-directory","permissions:wireguard-directory"):
    assert ids[key]["status"]=="PASS", ids[key]
print("PASS: root-mode systemd, conservative nftables non-PASS guard, SSH 0644 acceptance, protected-path permissions")
PY

# Adverse fixtures: permissive UFW policy, pending upgrades, DNS failure, and broad key mode.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_UFW_MODE=allow STUB_APT_LINE='2 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.' STUB_DNS_FAIL=1 STUB_BAD_PERMS=1 PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/adverse.json" 2>"$TMP/adverse.log"
ADVERSE_RC=$?
set -e
[[ "$ADVERSE_RC" -eq 2 ]] || fail "adverse fixture must return development exit 2, got $ADVERSE_RC"
python3 - "$TMP/adverse.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert ids["updates:apt-simulation"]["status"]=="WARNING", ids["updates:apt-simulation"]
assert ids["network:dns"]["status"]=="WARNING", ids["network:dns"]
assert ids["permissions:ssh-host-private-key"]["status"]=="WARNING", ids["permissions:ssh-host-private-key"]
print("PASS: permissive firewall conflict, pending updates, DNS failure, and insecure key-mode fixtures")
PY

# Sensitive-path ownership, symlink, and absence must be distinguished.
FS_OWNER="$TMP/owner-rootfs"
cp -a "$FS" "$FS_OWNER"
set +e
WOW_AUDIT_ROOT="$FS_OWNER" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_IPTABLES_MODE=drop STUB_BAD_OWNER=1 PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/owner.json" 2>"$TMP/owner.log"
OWNER_RC=$?
set -e
[[ "$OWNER_RC" -eq 2 ]] || fail "bad-owner fixture must return development exit 2"
python3 - "$TMP/owner.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["permissions:ssh-host-private-key"]["status"]=="WARNING", ids["permissions:ssh-host-private-key"]
print("PASS: non-root ownership on sensitive key path is reported")
PY

FS_LINK="$TMP/symlink-rootfs"
cp -a "$FS" "$FS_LINK"
rm -rf "$FS_LINK/etc/wireguard"
ln -s /tmp/wow-test-target "$FS_LINK/etc/wireguard"
set +e
WOW_AUDIT_ROOT="$FS_LINK" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/symlink.json" 2>"$TMP/symlink.log"
LINK_RC=$?
set -e
[[ "$LINK_RC" -eq 2 ]] || fail "symlink fixture must return development exit 2"
python3 - "$TMP/symlink.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["permissions:wireguard-directory"]["status"]=="WARNING", ids["permissions:wireguard-directory"]
assert "symlink" in ids["permissions:wireguard-directory"]["detail"], ids["permissions:wireguard-directory"]
print("PASS: sensitive directory symlink is reported as WARNING")
PY

FS_ABSENT="$TMP/absent-rootfs"
cp -a "$FS" "$FS_ABSENT"
rm -f "$FS_ABSENT/etc/ssh/ssh_host_rsa_key"
set +e
WOW_AUDIT_ROOT="$FS_ABSENT" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/absent.json" 2>"$TMP/absent.log"
ABSENT_RC=$?
set -e
[[ "$ABSENT_RC" -eq 2 ]] || fail "absent-path fixture must return development exit 2"
python3 - "$TMP/absent.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["permissions:ssh-host-private-key-rsa"]["status"]=="SKIPPED", ids["permissions:ssh-host-private-key-rsa"]
print("PASS: absent optional SSH host key is reported as SKIPPED")
PY

# Sensitive key and directory paths must have the expected filesystem object type.
FS_TYPE="$TMP/type-rootfs"
cp -a "$FS" "$FS_TYPE"
rm -f "$FS_TYPE/etc/ssh/ssh_host_ed25519_key"
mkdir "$FS_TYPE/etc/ssh/ssh_host_ed25519_key"
rm -rf "$FS_TYPE/etc/wireguard"
touch "$FS_TYPE/etc/wireguard"
set +e
WOW_AUDIT_ROOT="$FS_TYPE" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/path-type.json" 2>"$TMP/path-type.log"
TYPE_RC=$?
set -e
[[ "$TYPE_RC" -eq 2 ]] || fail "wrong sensitive path type fixture must retain development exit 2"
python3 - "$TMP/path-type.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["permissions:ssh-host-private-key"]["status"]=="WARNING", ids["permissions:ssh-host-private-key"]
assert "not a regular file" in ids["permissions:ssh-host-private-key"]["detail"]
assert ids["permissions:wireguard-directory"]["status"]=="WARNING", ids["permissions:wireguard-directory"]
assert "not a directory" in ids["permissions:wireguard-directory"]["detail"]
print("PASS: sensitive paths with wrong file/directory types are WARNING")
PY

# Malformed stat output must not be interpreted as restrictive metadata.
set +e
STUB_BAD_STAT=1 WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/stat-malformed.json" 2>"$TMP/stat-malformed.log"
STAT_RC=$?
set -e
[[ "$STAT_RC" -eq 2 ]] || fail "malformed stat fixture must retain development exit 2"
python3 - "$TMP/stat-malformed.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["permissions:ssh-host-private-key"]["status"]=="WARNING", ids["permissions:ssh-host-private-key"]
assert "could not be validated" in ids["permissions:ssh-host-private-key"]["detail"]
print("PASS: malformed stat metadata cannot produce permissions PASS")
PY

# nftables three-state parser: partial and failed parses must never yield firewall PASS.
for nft_mode in partial broken; do
  set +e
  WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE="$nft_mode" PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/nft-$nft_mode.json" 2>"$TMP/nft-$nft_mode.log"
  NFT_RC=$?
  set -e
  [[ "$NFT_RC" -eq 2 ]] || fail "nft $nft_mode fixture must return development exit 2"
  python3 - "$TMP/nft-$nft_mode.json" "$nft_mode" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
details=ids["fw:effective"]["detail"]
assert "nft=" in details, details
print("PASS: nftables "+sys.argv[2]+" parser state remains non-PASS")
PY
done

# Multiple nftables input base chains: all restrictive may pass; mixed policy must warn.
for nft_mode in multi_drop mixed; do
  set +e
  WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE="$nft_mode" PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/nft-$nft_mode.json" 2>"$TMP/nft-$nft_mode.log"
  NFT_RC=$?
  set -e
  [[ "$NFT_RC" -eq 2 ]] || fail "nft $nft_mode fixture must return development exit 2"
  python3 - "$TMP/nft-$nft_mode.json" "$nft_mode" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
actual=ids["fw:effective"]["status"]
detail=ids["fw:effective"]["detail"]
# iptables/ip6tables are intentionally unreadable in this fixture, so F16 requires aggregate WARNING.
assert actual=="WARNING", (sys.argv[2], ids["fw:effective"])
assert "needs-root" in detail, detail
if sys.argv[2]=="multi_drop":
    assert "nft=parsed-completely-all-input-chains-restrictive" in detail, detail
else:
    assert "nft=parsed-completely-mixed-input-policies" in detail, detail
print("PASS: nftables multiple input chains "+sys.argv[2]+" retain parser evidence while aggregate remains WARNING")
PY
done

# A restrictive nftables base-chain policy with an ACCEPT verdict rule is not a clean PASS.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=accept_rule PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/nft-accept-rule.json" 2>"$TMP/nft-accept-rule.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "nft accept-rule fixture must return development exit 2"
python3 - "$TMP/nft-accept-rule.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "nft=parsed-partially" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: nftables ACCEPT verdict rule prevents a restrictive-policy PASS")
PY

# iptables default DROP plus unreviewed INPUT ACCEPT rules must not produce PASS.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop_rules PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/iptables-accept-rule.json" 2>"$TMP/iptables-accept-rule.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "iptables accept-rule fixture must return development exit 2"
python3 - "$TMP/iptables-accept-rule.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "INPUT-DROP-rules-not-semantically-reviewed" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: iptables DROP with unreviewed ACCEPT rules cannot produce firewall PASS")
PY

# F10: an explicit iptables INPUT ACCEPT policy is a backend conflict.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=accept PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/iptables-policy-accept.json" 2>"$TMP/iptables-policy-accept.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "iptables ACCEPT policy fixture must return development exit 2"
python3 - "$TMP/iptables-policy-accept.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "INPUT-ACCEPT" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: iptables INPUT ACCEPT policy is surfaced as a firewall conflict")
PY

# F11: a ruleset without an input hook cannot establish inbound policy.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=no_input PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/nft-no-input.json" 2>"$TMP/nft-no-input.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "nft no-input fixture must return development exit 2"
python3 - "$TMP/nft-no-input.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "parsed-partially" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: nftables ruleset without input hook cannot produce firewall PASS")
PY

# F14: unknown backend state takes priority over restrictive evidence from another backend.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=unknown STUB_IPTABLES_MODE=drop PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/fw-unknown-state.json" 2>"$TMP/fw-unknown-state.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "unknown firewall state fixture must return development exit 2"
python3 - "$TMP/fw-unknown-state.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "nft=unknown-state" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: unknown firewall backend state overrides restrictive evidence")
PY

# F16: readable restrictive evidence must not hide another backend's root-limited state.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=drop STUB_IPTABLES_MODE=permission PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/fw-root-limited.json" 2>"$TMP/fw-root-limited.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "root-limited firewall fixture must return development exit 2"
python3 - "$TMP/fw-root-limited.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "needs-root" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: restrictive nftables evidence plus unreadable iptables cannot produce firewall PASS")
PY

# F13: running firewalld with unread zone policy must override restrictive iptables evidence.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop STUB_FIREWALLD_MODE=running PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/fw-firewalld.json" 2>"$TMP/fw-firewalld.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "firewalld fixture must return development exit 2"
python3 - "$TMP/fw-firewalld.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "firewalld=running-zone-policy-not-fully-parsed" in ids["fw:effective"]["detail"]
assert "INPUT-DROP" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: unknown firewalld zone policy overrides restrictive iptables evidence")
PY

# Unknown firewalld daemon state must override restrictive iptables evidence.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_NFT_MODE=permission STUB_IPTABLES_MODE=drop STUB_FIREWALLD_MODE=unknown PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/fw-firewalld-unknown.json" 2>"$TMP/fw-firewalld-unknown.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "unknown firewalld state fixture must return development exit 2"
python3 - "$TMP/fw-firewalld-unknown.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "firewalld=unknown-state" in ids["fw:effective"]["detail"], ids["fw:effective"]
assert "INPUT-DROP" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: unknown firewalld state overrides restrictive iptables evidence")
PY

# F16 precedence: an unknown backend state must override a separate backend that is root-limited.
set +e
WOW_AUDIT_ROOT="$FS" STUB_SYSTEMD_STATE=running STUB_UFW_MODE=inactive STUB_FIREWALLD_MODE=unknown STUB_NFT_MODE=permission STUB_IPTABLES_MODE=permission PATH="$ROOT_STUB:$STUB:$UTIL" bash "$SCRIPT" --json >"$TMP/fw-unknown-plus-root-limited.json" 2>"$TMP/fw-unknown-plus-root-limited.log"
FW_RC=$?
set -e
[[ "$FW_RC" -eq 2 ]] || fail "unknown plus root-limited firewall fixture must return development exit 2"
python3 - "$TMP/fw-unknown-plus-root-limited.json" <<'PY' || exit 1
import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
ids={x["id"]:x for x in d["results"]}
assert ids["fw:effective"]["status"]=="WARNING", ids["fw:effective"]
assert "firewalld=unknown-state" in ids["fw:effective"]["detail"], ids["fw:effective"]
assert "needs-root" in ids["fw:effective"]["detail"], ids["fw:effective"]
print("PASS: unknown firewall backend state overrides pure root-limited evidence")
PY

printf 'ALL HARNESS TESTS PASSED\n'
