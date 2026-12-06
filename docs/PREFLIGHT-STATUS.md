# Preflight implementation status

**Branch:** `feature/preflight-foundation-2026-12-06`  
**Current version:** `0.2.0-dev`  
**State:** expanded development implementation; not approved for VPS deployment.

## Implemented

- Read-only Bash audit framework with `PASS`, `WARNING`, `BLOCKED`, and `SKIPPED` records.
- Critical gates: effective root, Debian/Ubuntu family, systemd runtime/state, architecture, baseline utilities.
- Systemd captures exit status independently from output; output must contain exactly one state token; `running` is PASS only with exit code 0; degraded/transitional/maintenance/unknown states remain WARNING; offline remains BLOCKED.
- Hardware inventory: MemAvailable, CPU count, swap, root filesystem capacity. RAM target: at least 1024 MiB. Root filesystem: at least 10240 MB PASS; 2048–10239 MB WARNING; below 2048 MB BLOCKED.
- Network inventory: global-scope IPv4/IPv6 addresses, default routes, resolver lookup, bounded HTTPS/TCP 443 probe, local TCP/UDP listeners.
- Explicit warnings that global-scope addressing is not proof of public reachability and server-side checks do not prove client DNS/IPv6 leak protection.
- Conservative first-pass firewall evidence aggregation across UFW, firewalld, nftables, iptables and ip6tables. Unknown, permission-limited, partially parsed, or rule-bearing but semantically unreviewed evidence cannot produce a clean PASS.
- Service inventory, SSH configuration permission/syntax checks where safely available.
- APT simulation only; no package index refresh or package installation.
- Selected sensitive-path ownership/mode checks without reading private-key contents.
- Human-readable output and JSON output when Python 3 is available.
- Deliberate development verdict: always `NOT_READY`, exit code 2.
- Offline harness with temporary root filesystem and a restricted utility PATH; host-dependent identity, architecture, CPU, memory, swap, disk, date, and file metadata are stubbed for deterministic behavior.
- CI workflow for Bash syntax, ShellCheck, isolated harness, and a live read-only smoke on a fresh GitHub-hosted Ubuntu 24.04 runner.

## Validation evidence

Latest verified successful GitHub Actions run: **#200 / run ID 47603520870** on workflow commit `69db0f2715de4ed31219fc684f44df793525a95c`, using the GitHub-hosted Ubuntu 24.04 runner. Non-root and root-enabled read-only smokes both passed with 31 records; root gate was PASS and development verdict remained NOT_READY. The live read-only smoke emitted valid JSON with 31 records and retained `NOT_READY`. The same branch also passed the UFW inbound-ALLOW fail-closed regression in Run #177 / ID `47602895411`. Earlier runs #138 and #140 passed the firewalld unknown-policy and unknown-state regressions.

- Bash syntax: PASS.
- ShellCheck: PASS.
- Offline harness: PASS; output ended with `ALL HARNESS TESTS PASSED`.
- Firewall regression coverage includes the recoverable F10–F16 requirements: iptables INPUT ACCEPT conflict; nftables ruleset without input hook; all input base chains/mixed policies; firewalld unknown zone policy; unknown backend state priority; three-state parser partial/failed states; and F16 root-limited backend visibility.
- Additional hardening verifies nftables ACCEPT verdicts and iptables DROP with unreviewed INPUT rules cannot produce clean PASS.
- Permission regression coverage includes non-root ownership (WARNING), sensitive-path symlink (WARNING), and absent optional SSH host key (SKIPPED).
- APT regression cases verify zero-upgrade simulation remains WARNING, unrecognized output remains WARNING, failed simulation is SKIPPED, and pending upgrades remain WARNING.
- Deterministic timestamp fixtures verify the current index-age classification at the 7-day fresh boundary, 14-day aging boundary, stale (>14-day) case, and future timestamp clock-skew case. These test current implementation behavior only; they do not establish or replace the missing approved U1–U4 definitions.
- Network hardening rejects malformed default-route output instead of treating any non-empty text as a valid route; fixtures cover IPv6 route/address presence, absent IPv4 evidence, and malformed IPv4/IPv6 route output.
- DNS now requires a syntactically valid IPv4 address from `getent`; a zero exit code with malformed output remains WARNING. Resolver failure and malformed-answer fixtures pass.
- Run #136 passed Bash syntax, ShellCheck, and all offline harness fixtures, including UFW IPv6-disabled/unverified, active-IPv6-without-explicit-IPv6-firewall-evidence, and non-empty nftables fail-closed regression cases.
- Run #138 passed after adding a firewalld-running/zone-policy-unknown fixture alongside restrictive iptables INPUT DROP evidence; aggregate firewall status remains WARNING.
- Run #140 passed after adding a firewalld state-query error fixture alongside restrictive iptables INPUT DROP evidence; unknown firewalld state remains WARNING. The harness stubs the command response and does not validate real firewalld zone semantics.
- F1–F9 exact original definitions were not present in the recovered project context; do not infer or redefine them. Retrieve the original approved checklist before claiming full F1–F16 completion.
- Parser remains conservative and incomplete: non-empty nftables rulesets are now explicitly forced to WARNING because the current text parser does not semantically validate all rule expressions, jumps/gotos, sets, NAT, tables, interfaces, address/port scopes, connection tracking, flowtables, bridge families, or packet paths. Parser output is diagnostic only and cannot establish nftables PASS.

Run #140 is a CI fixture test on GitHub Actions' Ubuntu runner, not a clean Ubuntu 24.04 VM integration test and not a test on a VPS.
## Strict read-only boundaries

The audit does not install/update packages, modify firewall rules, change DNS/routes, start/stop/enable services, create users, generate keys, write configuration, or download/execute remote scripts.

The unattended-upgrades policy check is deliberately reported as `SKIPPED`: even a dry-run can have version-specific logging side effects. The harness now verifies conservative handling of zero-upgrade, malformed-output, failed, and pending-upgrade APT simulations, plus the 7-day/14-day/stale/clock-skew timestamp classifications. These timestamp thresholds are implementation behavior under test, not recovered approved U1–U4 requirements. APT simulation is not a substitute for a full security-update audit.

## Known limitations — not production-ready

- Firewall F1–F16 has **not yet been fully ported**. The current nftables parser is a limited text parser. Its output is diagnostic only; every non-empty nftables ruleset now causes WARNING until full semantic analysis is implemented. It also flags unreviewed ACCEPT/jump/goto/vmap/queue/return verdicts. iptables/ip6tables INPUT rules cause WARNING until semantically reviewed. It still does not fully evaluate all tables, base chains, jumps, sets, NAT, interface/address/port scopes, connection tracking, flowtables, bridge families, or effective packet paths. firewalld zone policy is not fully parsed. A firewall PASS remains only limited evidence, not proof that every ingress path is secure.
- Updates U1–U5 has **not yet been fully ported**. Current code estimates package-index freshness and runs an APT simulation. The unattended-upgrade policy is intentionally skipped under the strict read-only contract; package-list policy parsing and all original U1–U5 edge cases still need implementation/review.
- UDP reachability cannot be proven from local socket inventory; provider-side or remote endpoint testing is still required.
- DNS resolver success with a valid IPv4 answer does not prove resistance to DNS interception or client DNS leak protection.
- IPv6 address/route inventory does not prove tunnel routing or kill-switch behavior. Route parsing currently validates only that output begins with `default`; it does not prove gateway reachability or route policy.
- HTTPS probe is a bounded outbound check, not a general connectivity or censorship test.
- SSH checks cover the primary config path only; included files, alternate daemon arguments, authorized_keys, and effective remote exposure need additional review.
- Permission checks cover selected sensitive paths only; they do not audit every file or service.
- APT index freshness is an estimate based on package-list file timestamps and is not proof that all repositories or security advisories are current.
- The harness is offline and stub-based; it is not equivalent to a clean Ubuntu VM integration test.

## Remaining release gates

1. Retrieve the exact approved definitions for Firewall F1–F9 (not present in recovered context; do not infer them). Then complete static review and full port of F1–F16. CI Run #136 covers known F10–F16 states, ACCEPT/jump-rule hardening, IPv6 coverage regressions, and the new fail-closed guard that prevents every non-empty nftables ruleset from producing PASS. Full semantic/packet-path limitations remain.
2. Recover the exact approved definitions for Updates U1–U5 before claiming full coverage. Current tests cover APT simulation zero-upgrade, malformed-output, failure, pending-upgrade, and timestamp freshness/clock-skew classification. These do not replace the exact approved U1–U4 definitions. U5 is known: `updates:unattended-policy` may PASS only when unattended-upgrade reports no pending packages and `APT_FRESHNESS_STATUS=fresh`; otherwise it remains SKIPPED. Do not execute unattended-upgrade under the current strict read-only contract. Recover U1–U4, then implement the approved package-name and privilege semantics without compromising read-only guarantees.
3. Permission fixtures now cover non-root ownership, symlink, and absent optional paths; expand to directory/file-specific ownership and mode edge cases.
4. Route and DNS fixtures now cover malformed output, missing IPv4 evidence, IPv6 route/address presence, resolver failure, and malformed DNS answers; extend with additional edge cases only after reviewing their exact acceptance requirements.
5. Run the GitHub Actions harness and resolve every failure after each change.
6. Run ShellCheck and a clean Ubuntu 24.04 VM test.
7. Perform a manual read-only review of the final script and prove no mutating command path exists.
8. Only after these gates pass, propose a release candidate. Do not merge to `main` or run on a VPS without separate approval.

## Next phase after Preflight

Hosting acceptance remains a separate gate. No VPS is currently approved or provisioned. Do not install Hiddify, Xray, WireGuard, AmneziaWG, Docker, or any VPN server component until the provider is explicitly approved and the owner authorizes the exact deployment plan.


## Latest verification — Run #165 (2026-12-06)

- Run #165 / ID `47602319363` on commit `73046f7d4f572a73a1e531791a55d8d3fcc0e445` completed successfully.
- Runner image: GitHub-hosted Ubuntu 24.04.
- Bash syntax: PASS; ShellCheck: PASS; isolated regression harness: PASS; live read-only runner smoke: PASS.
- The harness now constrains the executed audit's PATH to explicit utility symlinks and stubs, including host-derived identity, architecture, CPU count, memory/swap, disk, date, and file metadata. It no longer inherits the host PATH for test invocations. `cat` is explicitly whitelisted for nft fixture generation.
- Systemd parser now rejects empty/multi-line output and rejects a `running` state paired with a non-zero exit code. Regression fixtures cover multiline output and inconsistent exit status.
- Live Ubuntu 24.04 smoke emitted valid JSON with 30 records and correctly retained `NOT_READY`. This was a non-root runner smoke, not a root-complete host audit, dedicated VM security acceptance, or VPS test.
- No firewall, route, DNS, service, package, or system configuration was changed. No deployment or merge occurred.


## Intermediate CI failures resolved

- Run #149 / ID `47602022538` did not pass Bash syntax after an intermediate Systemd edit. The source file was restored from the last clean baseline and the Systemd change was reapplied with a complete block replacement; the subsequent syntax check passed.
- Run #161 / ID `47602179523` passed syntax and ShellCheck but failed an nftables fixture because the newly restricted PATH omitted the `cat` utility used by the fixture stub. `cat` was added explicitly to the harness utility whitelist.
- Run #163 / ID `47602229587` then passed the full isolated harness. Run #165 subsequently passed the Ubuntu 24.04 runner smoke as well.
- These failed intermediate runs remain part of the audit history; they are not represented as successful validations.


## Systemd regression expansion — Run #171 (2026-12-06)

- Commit: `d34f9f43ccc63f004ce61e4dc5bb963020268e94`.
- GitHub Actions Run #171 / ID `47602678883`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only Ubuntu 24.04 smoke all passed.
- Harness now checks Systemd states `multiline`, `running_bad_rc`, `unknown`, `starting`, `stopping`, `maintenance`, and `offline`; offline must be BLOCKED and all other non-healthy states WARNING.
- Harness also removes the fixture's `/run/systemd/system` directory and verifies that the audit reports Systemd BLOCKED rather than assuming a healthy service manager.
- This remains stub-based state-machine coverage plus non-root runner smoke; it is not a root-complete Ubuntu VM or VPS acceptance test.
- PR #1 remains Draft/Open/Unmerged; main and host/network configuration remain unchanged.


## Static read-only contract scan expansion — Run #174 (2026-12-06)

- Commit: `080e751b2f9dbe6ae1a33fade007e911d61b69d6`.
- GitHub Actions Run #174 / ID `47602810691`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, expanded offline harness, and live read-only runner smoke all passed.
- Harness now scans the audit source for common mutating package-manager, service-manager, firewall, nftables, iptables, routing, sysctl, account, key-generation, and filesystem command forms. Full-line comments are excluded from this scan.
- The scanner self-test injects representative `ip route add` and `apt-get install` commands into a temporary fixture and verifies that both are detected.
- This is a conservative pattern scan, not a formal proof that arbitrary shell code is side-effect-free. Manual source review and VM validation remain release gates.
- PR #1 remains Draft/Open/Unmerged; main and host/network configuration remain unchanged.


## UFW inbound-rule false-PASS guard — Run #177 (2026-12-06)

- Code commit: `1e0083189f7370cd4d7c16f1bcedd5195593feb8`; harness commit: `64a1fc803bead06b475696df3ac2b9df4702b57c`.
- GitHub Actions Run #177 / ID `47602895411`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only runner smoke all passed.
- Finding: UFW's default incoming-deny policy alone is insufficient to infer restrictive effective policy when explicit inbound `ALLOW` or `LIMIT` rules exist.
- Change: the audit now marks active UFW inbound ALLOW/LIMIT rules as `FW_UNKNOWN_POLICY` with detail `ufw=active-inbound-allow-rules-not-semantically-reviewed`; the aggregate firewall verdict remains WARNING rather than PASS.
- Regression fixture: active UFW, default incoming deny, IPv6 enabled, explicit `22/tcp ALLOW IN Anywhere`, plus restrictive iptables evidence and nft permission-limited evidence. Expected aggregate result: WARNING.
- This guard does not parse UFW rule source/interface/protocol/destination scopes; it deliberately fails closed. Full firewall semantic analysis remains incomplete.
- PR #1 remains Draft/Open/Unmerged; main and host/network configuration remain unchanged.


## Complete Systemd state matrix — Run #180 (2026-12-06)

- Harness commit: `ecb9d366565539d95edd74ba2bafc51631db9934`.
- GitHub Actions Run #180 / ID `47602994630`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only runner smoke all passed.
- The Systemd state matrix now explicitly covers `degraded`, `starting`, `stopping`, `initializing`, `maintenance`, `unknown`, `offline`, multi-line output, and a `running` token with a non-zero exit code. The missing-runtime-directory test also remains in place.
- Expected classifications: `offline` and missing runtime are BLOCKED; all non-healthy/ambiguous states are WARNING; only `running` with exit code zero can be PASS.
- This closes the Systemd state-classification regression task in the development harness, not the overall Preflight release gate.


## Manual read-only source review — 2026-12-06

Reviewed the current `scripts/wow-preflight-audit.sh` (448 lines) after the Systemd, UFW and network-reporting hardening changes.

- No `source`, `eval`, or `exec` command path was found.
- No filesystem write redirection, append redirection, `tee`, or direct file mutation command was found in the audit script.
- External commands used are inventory/read probes: `systemctl is-system-running/list-units`, `ip` address/route show, `getent`, bounded `curl` output to `/dev/null`, `ss`, `ufw status`, `firewall-cmd --state`, `nft list ruleset`, `iptables -S`, `sshd -t`, `apt-get -s`, `stat`, `find -printf`, `df`, `free`, `uname`, `id`, and `date`.
- The expanded static pattern scanner passed its self-test for route and package mutation commands in Run #174; current harness and read-only runner smoke passed again in Run #180.
- Scope limitation: this is a source review of the current script, not a proof against side effects in every external utility/version or shell/runtime behavior. `apt-get -s` and bounded HTTPS/DNS probes are still external read-only queries; a dedicated clean Ubuntu 24.04 VM is required before release.
- No command was executed against the user's phone, local network, VPS, or production host.


## IPv4 scope and public inbound reachability — Run #189 (2026-12-06)

- Code commit: `1869bde225e69f0ffd624e802a1348d73020bc44`; harness commit: `4db6d8a37fc955251cd1dda5f86a85c951556796`; final printf normalization commit: `73af45431c59253a6481691ebf0d247a803552b5`.
- GitHub Actions Run #189 / ID `47603160489`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only runner smoke all passed; JSON smoke contained 31 unique records and retained `NOT_READY`.
- Network report now always includes `network:public-inbound-reachability` as WARNING: outbound HTTPS and local listeners do not prove inbound public reachability or provider NAT/firewall mapping; an external-host probe is required.
- IPv4 address records explicitly distinguish Linux global scope from public reachability. A fixture with RFC1918 `10.20.30.40/24` remains a global-scope address record but is not represented as public reachability.
- Existing fixture with absent IPv4 address/default route remains WARNING, not BLOCKED; IPv6-only/NAT-like environments are not automatically rejected.
- These checks close the documented local inventory/reporting requirement, not real public inbound reachability. External network validation remains a deployment acceptance test.


## Sensitive-path type and metadata validation — Run #194 (2026-12-06)

- Code commit: `14579d37915bae37f523e6819deac0602a46060d`; harness commit: `254d092282ec7cd962e794e681f8c2a566b39ed5`.
- GitHub Actions Run #194 / ID `47603260848`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only runner smoke all passed; JSON smoke emitted 31 unique records and retained `NOT_READY`.
- Sensitive-path checks now verify expected object type before owner/mode checks: SSH host private keys must be regular files; `/root/.ssh` and `/etc/wireguard` must be directories.
- Malformed `stat` output cannot be treated as secure metadata; it produces WARNING.
- Harness covers wrong object types, malformed stat metadata, non-root ownership, broad key permissions, symlink, absent optional path, and the accepted `sshd_config` mode 0644 case.
- This closes the selected sensitive-path validation task, not a full filesystem permission audit. Only four sensitive paths are inspected; other files and service-specific ownership requirements remain outside scope.


## Human/JSON output and critical-gate continuity — Run #197 (2026-12-06)

- Harness commit: `bc98506c231e1579a0de50d4bc7cb7a0c3cec6a4`.
- GitHub Actions Run #197 / ID `47603365424`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, and live read-only runner smoke all passed.
- Human-mode fixture verifies the report title, the explicit inbound-public-reachability WARNING, the `NOT_READY` development verdict, and 31-record count; it also verifies human mode does not emit JSON to stdout.
- JSON mode is parsed in CI smoke, checks unique record IDs, and retains `NOT_READY`.
- Critical-gate continuity fixture verifies independent inventory (including memory) continues after a critical failure.
- This closes the current JSON/human presentation and independent-inventory regression task. It does not complete Firewall/Updates criteria or VM acceptance.


## Root-enabled Ubuntu 24.04 runner smoke — Run #200 (2026-12-06)

- Workflow commit: `69db0f2715de4ed31219fc684f44df793525a95c`.
- GitHub Actions Run #200 / ID `47603520870`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, offline regression harness, non-root read-only smoke, and root-enabled read-only smoke all passed.
- Non-root and `sudo` root executions each emitted valid JSON with 31 unique records. The root execution verified `critical:root = PASS`; both executions retained the development gate `NOT_READY` and exit code 2.
- This validates the root execution path on an ephemeral GitHub-hosted Ubuntu 24.04 runner. It is stronger than the earlier non-root smoke but is not a dedicated clean VM acceptance test: the runner has preinstalled tools and GitHub-specific services, and no separate snapshot/revert or minimal-image test was performed.
- No user host, phone, home network, or VPS was touched. No deploy or merge occurred.

## Latest PR-head verification — Run #202 (2026-12-06)

- PR-head commit: `0b8b736f02031364eba1375956f738ee48bd900c`.
- GitHub Actions Run #202 / ID `47603587557`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, isolated offline regression harness, non-root read-only smoke, and root-enabled read-only smoke all completed successfully.
- This confirms the current PR head passes the existing development workflow. It does not close the outstanding Firewall F1–F16 or Updates U1–U5 requirements, does not replace a clean minimal-image VM acceptance, and is not VPS readiness evidence.
- PR #1 remains Draft/Open/Unmerged. `main`, user devices, home network, and VPS infrastructure remain untouched.

## F16 precedence regression fix — Run #207 (2026-12-06)

- Logic fix commit: `4fea89c6ac4f04946f052e2d993fb7c9df3d0e43`.
- Regression harness commit: `aaecdcb189d0da0777cba1e1dea06990957be0dc`.
- GitHub Actions Run #207 / ID `47603994726`: SUCCESS on GitHub-hosted Ubuntu 24.04.
- Bash syntax, ShellCheck, isolated offline regression harness, non-root read-only smoke, and root-enabled read-only smoke all passed.
- Finding: the aggregate firewall decision previously evaluated the pure root-limited SKIPPED case before considering unknown backend state. A backend inspection error could therefore be hidden by a different backend requiring root.
- Fix: SKIPPED now applies only when root-limited evidence is the sole unresolved condition; any unknown state, unknown policy, or conflict takes precedence and yields WARNING.
- New F16 fixture: firewalld state query returns an unexpected error while nftables and iptables are permission-limited and UFW is inactive. Expected aggregate status is WARNING; the regression passed.
- Scope remains conservative: this corrects verdict precedence only. It does not complete nftables/firewalld semantic analysis, recover F1–F9 or U1–U4, or establish clean VM/VPS readiness.
- PR #1 remains Draft/Open/Unmerged; main and all external hosts/networks remain untouched.
