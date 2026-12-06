# Preflight implementation status

**Branch:** `feature/preflight-foundation-2026-12-06`  
**Current version:** `0.2.0-dev`  
**State:** expanded development implementation; not approved for VPS deployment.

## Implemented

- Read-only Bash audit framework with `PASS`, `WARNING`, `BLOCKED`, and `SKIPPED` records.
- Critical gates: effective root, Debian/Ubuntu family, systemd runtime/state, architecture, baseline utilities.
- Systemd captures exit status independently from output; running, degraded, transitional, offline, and unknown states are distinct.
- Hardware inventory: MemAvailable, CPU count, swap, root filesystem capacity. RAM target: at least 1024 MiB. Root filesystem: at least 10240 MB PASS; 2048–10239 MB WARNING; below 2048 MB BLOCKED.
- Network inventory: global-scope IPv4/IPv6 addresses, default routes, resolver lookup, bounded HTTPS/TCP 443 probe, local TCP/UDP listeners.
- Explicit warnings that global-scope addressing is not proof of public reachability and server-side checks do not prove client DNS/IPv6 leak protection.
- Conservative first-pass firewall evidence aggregation across UFW, firewalld, nftables, iptables and ip6tables. Unknown, permission-limited, partially parsed, or rule-bearing but semantically unreviewed evidence cannot produce a clean PASS.
- Service inventory, SSH configuration permission/syntax checks where safely available.
- APT simulation only; no package index refresh or package installation.
- Selected sensitive-path ownership/mode checks without reading private-key contents.
- Human-readable output and JSON output when Python 3 is available.
- Deliberate development verdict: always `NOT_READY`, exit code 2.
- Offline harness with temporary root filesystem and PATH stubs.
- CI workflow for Bash syntax, ShellCheck, and the isolated harness.

## Validation evidence

Latest verified successful GitHub Actions run: **#92 / run ID 47599591987** on commit `98de8b776ab2babe2c1e69d7e118da77ff7302d7`.

- Bash syntax: PASS.
- ShellCheck: PASS.
- Offline harness: PASS; output ended with `ALL HARNESS TESTS PASSED`.
- Existing cases still pass: Systemd states, critical-gate continuation, root-limited firewall visibility, restrictive nftables policy evidence, partial/failed parser states, multiple input chains, firewalld unknown zone policy, UFW conflict, APT simulation, DNS failure, permissions, JSON output, and static mutation-pattern scan.
- Added regression coverage for known firewall requirements: F10 iptables INPUT ACCEPT conflict; F11 nftables ruleset without an input hook; F14 unknown backend state taking priority over restrictive evidence; F15 parser partial/failed states; F16 unreadable backend preventing PASS when restrictive evidence exists elsewhere. Existing tests also cover F12 multiple nftables input chains/mixed policies and F13 firewalld running with unknown zone policy.
- Additional hardening tests verify nftables ACCEPT verdicts and iptables DROP with unreviewed INPUT rules cannot produce a clean PASS.
- F1–F9 exact original definitions were not present in the recovered project context; do not infer or redefine them. Retrieve the original approved checklist before claiming full F1–F16 completion.
- The parser remains intentionally conservative and incomplete. It does not semantically validate all rule expressions, jumps/gotos, sets, NAT, tables, interfaces, address/port scopes, or packet paths.

Run #92 is a CI fixture test on GitHub's Ubuntu 26.04 runner, not a clean Ubuntu 24.04 VM integration test and not a test on the user's VPS.
## Strict read-only boundaries

The audit does not install/update packages, modify firewall rules, change DNS/routes, start/stop/enable services, create users, generate keys, write configuration, or download/execute remote scripts.

The unattended-upgrades policy check is deliberately reported as `SKIPPED`: even a dry-run can have version-specific logging side effects. APT simulation is not a substitute for a full security-update audit.

## Known limitations — not production-ready

- Firewall F1–F16 has **not yet been fully ported**. The current nftables parser is a limited text parser. It now refuses a clean PASS when an input chain contains unreviewed ACCEPT/jump/goto/vmap/queue/return verdicts, and iptables/ip6tables INPUT rules cause WARNING until semantically reviewed. It still does not fully evaluate all tables, base chains, jumps, sets, NAT, interface/address/port scopes, connection tracking, flowtables, bridge families, or effective packet paths. firewalld zone policy is not fully parsed. A firewall PASS remains only limited evidence, not proof that every ingress path is secure.
- Updates U1–U5 has **not yet been fully ported**. Current code estimates package-index freshness and runs an APT simulation. The unattended-upgrade policy is intentionally skipped under the strict read-only contract; package-list policy parsing and all original U1–U5 edge cases still need implementation/review.
- UDP reachability cannot be proven from local socket inventory; provider-side or remote endpoint testing is still required.
- DNS resolver success does not prove resistance to DNS interception or client DNS leak protection.
- IPv6 address/route inventory does not prove tunnel routing or kill-switch behavior.
- HTTPS probe is a bounded outbound check, not a general connectivity or censorship test.
- SSH checks cover the primary config path only; included files, alternate daemon arguments, authorized_keys, and effective remote exposure need additional review.
- Permission checks cover selected sensitive paths only; they do not audit every file or service.
- APT index freshness is an estimate based on package-list file timestamps and is not proof that all repositories or security advisories are current.
- The harness is offline and stub-based; it is not equivalent to a clean Ubuntu VM integration test.

## Remaining release gates

1. Retrieve the exact approved definitions for Firewall F1–F9 (not present in recovered context; do not infer them). Then complete static review and full port of F1–F16. CI Run #92 covers known F10–F16 states plus ACCEPT/jump-rule hardening; full semantic/packet-path limitations remain.
2. Port Updates U1–U5 completely, preserving freshness/clock-skew handling, unattended-policy semantics, package-name validation, and non-root APT simulation behavior without compromising read-only guarantees.
3. Expand permissions fixtures for ownership, mode, symlink, and absent-path cases.
4. Add IPv4/IPv6 route and DNS failure fixtures.
5. Run the GitHub Actions harness and resolve every failure after each change.
6. Run ShellCheck and a clean Ubuntu 24.04 VM test.
7. Perform a manual read-only review of the final script and prove no mutating command path exists.
8. Only after these gates pass, propose a release candidate. Do not merge to `main` or run on a VPS without separate approval.

## Next phase after Preflight

Hosting acceptance remains a separate gate. No VPS is currently approved or provisioned. Do not install Hiddify, Xray, WireGuard, AmneziaWG, Docker, or any VPN server component until the provider is explicitly approved and the owner authorizes the exact deployment plan.
