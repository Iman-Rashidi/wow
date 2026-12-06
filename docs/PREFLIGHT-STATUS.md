# Preflight implementation status

**Branch:** `feature/preflight-foundation-2026-12-06`  
**Current version:** `0.2.0-dev`  
**State:** expanded development implementation; not approved for VPS deployment.

## Implemented

- Read-only Bash audit framework with `PASS`, `WARNING`, `BLOCKED`, and `SKIPPED` records.
- Critical gates: effective root, Debian/Ubuntu family, systemd runtime/state, architecture, baseline utilities.
- Systemd captures exit status independently from output; running, degraded, transitional, offline, and unknown states are distinct.
- Hardware inventory: MemAvailable, CPU count, swap, root filesystem capacity.
- Network inventory: global-scope IPv4/IPv6 addresses, default routes, resolver lookup, bounded HTTPS/TCP 443 probe, local TCP/UDP listeners.
- Explicit warnings that global-scope addressing is not proof of public reachability and server-side checks do not prove client DNS/IPv6 leak protection.
- Conservative firewall evidence aggregation across UFW, firewalld, nftables, iptables and ip6tables. Mixed, unknown, permission-limited, or partially parsed evidence cannot produce a clean PASS.
- Service inventory, SSH configuration permission/syntax checks where safely available.
- APT simulation only; no package index refresh or package installation.
- Sensitive-path ownership/mode checks without reading private-key contents.
- Human-readable output and JSON output when Python 3 is available.
- Deliberate development verdict: always `NOT_READY`, exit code 2.
- Offline harness with temporary root filesystem and PATH stubs.
- CI workflow for Bash syntax, ShellCheck when preinstalled, and the isolated harness.

## Strict read-only boundaries

The audit does not install/update packages, modify firewall rules, change DNS/routes, start/stop/enable services, create users, generate keys, write configuration, or download/execute remote scripts.

The unattended-upgrades policy check is deliberately reported as `SKIPPED`: even a dry-run can have version-specific logging side effects. APT simulation is not a substitute for a full security-update audit.

## Known limitations — not production-ready

- Firewall parsers are conservative text-based evidence checks, not a complete semantic evaluation of nftables/iptables chains, jumps, sets, NAT, all tables, or packet paths. firewalld zone policy is not fully parsed. A firewall PASS means only that restrictive evidence was observed, not that every ingress path is secure.
- nftables parsing is intentionally limited to visible input base-chain policy lines; it does not prove complete ruleset semantics.
- UDP reachability cannot be proven from local socket inventory; provider-side or remote endpoint testing is still required.
- DNS resolver success does not prove resistance to DNS interception or client DNS leak protection.
- IPv6 address/route inventory does not prove tunnel routing or kill-switch behavior.
- HTTPS probe is a bounded outbound check, not a general connectivity or censorship test.
- SSH checks cover the primary config path only; included files, alternate daemon arguments, authorized_keys, and effective remote exposure need additional review.
- Permission checks cover selected sensitive paths only; they do not audit every file or service.
- APT index freshness is an estimate based on package-list file timestamps and is not proof that all repositories or security advisories are current.
- The harness is offline and stub-based; it is not equivalent to a clean Ubuntu VM integration test.

## Remaining release gates

1. Review the complete firewall parser against fixture cases, including all F1–F16 edge cases.
2. Expand Updates fixtures for stale/fresh/clock-skew, simulation errors, and package counts.
3. Expand permissions fixtures for ownership, mode, symlink, and absent-path cases.
4. Add IPv4/IPv6 route and DNS failure fixtures.
5. Run the GitHub Actions harness and resolve every failure.
6. Run ShellCheck and a clean Ubuntu 24.04 VM test.
7. Perform a manual read-only review of the final script and prove no mutating command path exists.
8. Only after these gates pass, propose a release candidate. Do not merge to `main` or run on a VPS without separate approval.

## Next phase after Preflight

Hosting acceptance remains a separate gate. No VPS is currently approved or provisioned. Do not install Hiddify, Xray, WireGuard, AmneziaWG, Docker, or any VPN server component until the provider is explicitly approved and the owner authorizes the exact deployment plan.
