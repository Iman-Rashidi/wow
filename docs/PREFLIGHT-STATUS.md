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
- Conservative firewall evidence aggregation across UFW, firewalld, nftables, iptables and ip6tables. Mixed, unknown, permission-limited, or partially parsed evidence cannot produce a clean PASS.
- Service inventory, SSH configuration permission/syntax checks where safely available.
- APT simulation only; no package index refresh or package installation.
- Selected sensitive-path ownership/mode checks without reading private-key contents.
- Human-readable output and JSON output when Python 3 is available.
- Deliberate development verdict: always `NOT_READY`, exit code 2.
- Offline harness with temporary root filesystem and PATH stubs.
- CI workflow for Bash syntax, ShellCheck, and the isolated harness.

## Validation evidence

Latest verified successful GitHub Actions run before the newest harness-only commits: **#61 / run ID 47598088410** (commit `4cd3f6bcab39b785b85212060d9d4381ec30486d`). Run #59 / `47598042898` also completed successfully earlier.

- Bash syntax: PASS.
- ShellCheck: PASS.
- Isolated harness: PASS.
- Covered cases on the last verified CI run: Systemd degraded and running; critical gate continuation; IPv4 fixture detection; firewall needs-root aggregation; restrictive nftables DROP evidence; nftables parsed-partially and parse-failed states; permissive UFW conflict; APT pending-upgrade simulation; DNS failure; SSH config mode 0644 acceptance; protected-path restrictive and insecure modes; JSON output; static mutation-pattern scan.
- Added after that CI run: multiple nftables input base-chain fixtures (all DROP vs mixed DROP/ACCEPT), F16 root-limited visibility fixture (restrictive nftables plus unreadable iptables), and firewalld-running/zone-policy-unknown fixture. These additions are committed but **have not yet been executed by CI**; no run has been verified for the current branch head.
- Harness output ended with `ALL HARNESS TESTS PASSED`.

This is a CI fixture test on GitHub's Ubuntu 26.04 runner, not a clean Ubuntu 24.04 VM integration test and not a test on the user's VPS.

## Strict read-only boundaries

The audit does not install/update packages, modify firewall rules, change DNS/routes, start/stop/enable services, create users, generate keys, write configuration, or download/execute remote scripts.

The unattended-upgrades policy check is deliberately reported as `SKIPPED`: even a dry-run can have version-specific logging side effects. APT simulation is not a substitute for a full security-update audit.

## Known limitations — not production-ready

- Firewall F1–F16 has **not yet been fully ported**. Current code is a conservative first-pass aggregation, not the complete reviewed three-state nftables parser and backend evidence model. It does not semantically evaluate all nftables/iptables chains, jumps, sets, NAT, tables, or packet paths. firewalld zone policy is not fully parsed. A firewall PASS means only that restrictive evidence was observed, not that every ingress path is secure.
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

1. Complete static review of Firewall F1–F16 and the three-state nft parser; execute the newly added multi-chain, root-limited visibility, and firewalld uncertainty fixtures, then add remaining backend conflict edge cases.
2. Port Updates U1–U5 completely, preserving freshness/clock-skew handling, unattended-policy semantics, package-name validation, and non-root APT simulation behavior without compromising read-only guarantees.
3. Expand permissions fixtures for ownership, mode, symlink, and absent-path cases.
4. Add IPv4/IPv6 route and DNS failure fixtures.
5. Run the GitHub Actions harness and resolve every failure after each change.
6. Run ShellCheck and a clean Ubuntu 24.04 VM test.
7. Perform a manual read-only review of the final script and prove no mutating command path exists.
8. Only after these gates pass, propose a release candidate. Do not merge to `main` or run on a VPS without separate approval.

## Next phase after Preflight

Hosting acceptance remains a separate gate. No VPS is currently approved or provisioned. Do not install Hiddify, Xray, WireGuard, AmneziaWG, Docker, or any VPN server component until the provider is explicitly approved and the owner authorizes the exact deployment plan.
