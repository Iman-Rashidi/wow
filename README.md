# WOW — Independent Personal VPN

Self-managed VPN infrastructure for Android and Windows/Linux, with user-controlled keys, routing, and server configuration.

## Product objective
- Operate our own VPN gateway rather than subscribe to a commercial VPN service.
- Make destination websites see the VPN gateway's public egress IP, not the user's home ISP address.
- Keep client and server private keys out of GitHub.
- Start with one independently hosted gateway; add multiple countries and optional multi-hop routing only after the first gateway is secure and reliable.
- Prefer zero-cost hosting, but never assume that free, permanent, no-identity hosting exists.

## Security invariants
- Client private keys are generated and retained on the client device.
- The repository stores public keys and non-secret desired-state metadata only.
- Server private keys are generated on the server and never committed.
- GitHub Actions performs validation only; it does not deploy or access infrastructure.
- No workflow secrets are required in the planning/validation phase.
- No artificial workload is used to evade a cloud provider's idle-resource policies.
- No home-hosted exit gateway: public destinations must not receive the home ISP IP as the VPN egress address.
- A VPN gateway provider can still observe the source IP connecting to the gateway; a VPN does not hide that connection from the hosting provider.

## Planned architecture
- Control plane: this GitHub repository and validation workflows.
- Client devices: Android and Windows/Linux.
- Initial data plane: one provider-approved VPS outside the user's home network, with a WireGuard-compatible tunnel and NAT egress.
- Future expansion: additional country gateways; optional two-hop routing only if a concrete privacy or routing requirement justifies the extra cost and complexity.
- Administration: authenticated private management path; no public SSH exposure where feasible.
- DNS, IPv6, routing, firewall, and kill-switch behavior must be tested before real use.
- AmneziaWG and censorship-resistance transports are compatibility/research gates, not assumed capabilities.

## Hosting constraints
- Target cost: EUR 0.
- Do not create paid resources, enter a paid plan, or accept a charge without explicit owner approval.
- Do not use fake identity, address, phone, or payment details.
- A provider may require account details or identity/payment verification; if that conflicts with the owner's privacy requirement, reject that provider.
- Free-tier availability, bandwidth, uptime, UDP support, and reclamation terms must be verified from current provider documentation before provisioning.

## Repository layout
- `.github/workflows/`: CI validation.
- `peers/`: public client keys and non-secret peer metadata.
- `templates/`: examples only; never put live private keys here.
- `scripts/`: local validation utilities.
- `docs/`: architecture, security, and decision records.

## Current status
- GitOps skeleton and peer-registry validation exist on `main`.
- Preflight foundation is being developed on `feature/preflight-foundation-2026-12-06` in draft PR #1.
- Preflight `0.2.0-dev` includes read-only system, network, first-pass firewall, service, APT-simulation, and selected permissions inventory plus an offline stub-based harness. Latest verified GitHub Actions run #200 (`47603520870`) on workflow commit `69db0f2715de4ed31219fc684f44df793525a95c` passed Bash syntax, ShellCheck, the restricted-PATH offline regression harness, and a live read-only smoke on a fresh GitHub-hosted Ubuntu 24.04 runner. The smoke emitted valid JSON with 30 records and correctly returned the development `NOT_READY` verdict. Runs #138 and #140 additionally verify that firewalld running with unparsed zone policy, and firewalld state-query errors, both remain WARNING even when iptables reports INPUT DROP. The fail-closed rule still keeps every non-empty nftables ruleset at WARNING until semantic analysis is complete. Regression coverage includes recoverable firewall F10–F16 states, false-PASS prevention for unreviewed ACCEPT rules, permission checks for non-root ownership/symlink/absent optional paths, APT simulation zero-upgrade/malformed-output/failure/pending-upgrade states, deterministic 7-day/14-day/stale/clock-skew package-index timestamp classifications, IPv4/IPv6 route fixtures, malformed route rejection, and DNS failure/malformed-answer rejection. Timestamp tests cover current implementation behavior only; they do not replace the missing approved U1–U4 definitions. Route/DNS tests are offline fixtures, not proof of public reachability or client leak protection. The exact original F1–F9 definitions still need to be recovered; do not infer them. The Ubuntu 24.04 smoke is a non-root GitHub-hosted runner check, not a root-complete VM security acceptance or VPS test. Firewall F1–F16 and Updates U1–U5 are not yet fully ported; the script deliberately returns `NOT_READY` and is not a VPS readiness gate. Android client requirements specify no Root and OS-level Always-on VPN/Block connections without VPN; no client app or phone tests exist yet.
- No VPS is approved or provisioned; no tunnel is active; no VPN software has been deployed.
- Hosting feasibility remains unresolved. Do not create a cloud resource until a provider passes the documented acceptance gates and the owner approves it.

## Validation
Run peer-registry validation locally:

```bash
python3 scripts/validate-peers.py
```

The Preflight workflow runs `bash -n`, ShellCheck, and an isolated harness. These are development tests, not a clean Ubuntu VM test or host-readiness proof. See [Preflight implementation status](docs/PREFLIGHT-STATUS.md) and run the offline harness with `bash tests/preflight-harness.sh`.


Latest Systemd regression validation: GitHub Actions Run #171 / ID `47602678883` on commit `d34f9f43ccc63f004ce61e4dc5bb963020268e94` passed Bash syntax, ShellCheck, the expanded offline harness (all Systemd state classifications and missing runtime directory), and the Ubuntu 24.04 read-only runner smoke. This is not a root-complete VM or VPS acceptance test.


Latest validation: GitHub Actions Run #174 / ID `47602810691` on commit `080e751b2f9dbe6ae1a33fade007e911d61b69d6` passed Bash syntax, ShellCheck, the expanded offline harness, and Ubuntu 24.04 read-only runner smoke. The harness includes a static read-only pattern scan and self-test for route/package mutation commands. This is not a formal proof of read-only behavior or a root-complete VM/VPS test.


Latest Firewall validation: GitHub Actions Run #177 / ID `47602895411` passed Bash syntax, ShellCheck, offline regression harness, and Ubuntu 24.04 read-only runner smoke. A new fail-closed guard prevents active UFW default-deny configurations with explicit inbound ALLOW/LIMIT rules from producing firewall PASS until those rules are semantically reviewed. This remains conservative evidence handling, not complete firewall analysis.


Systemd state matrix completion: GitHub Actions Run #180 / ID `47602994630` passed Bash syntax, ShellCheck, offline regression harness, and Ubuntu 24.04 read-only runner smoke. Tests cover degraded, starting, stopping, initializing, maintenance, unknown, offline, malformed multi-line output, inconsistent exit code, and missing systemd runtime directory. This closes the Systemd state-classification regression task only; Preflight remains NOT_READY.


Manual read-only source review (2026-12-06): reviewed the current 442-line audit script. No source/eval/exec, filesystem write redirection, tee, or direct file mutation command path was found. The script's external commands are limited to system, network, firewall, SSH config, APT simulation, and file metadata read probes. This is a bounded source review, not proof against side effects in every external utility or version; a dedicated clean Ubuntu 24.04 VM remains required. Run #180 / ID `47602994630` passed the complete Systemd regression matrix and read-only smoke.


Latest network-inventory validation: GitHub Actions Run #189 / ID `47603160489` passed Bash syntax, ShellCheck, offline regression harness, and Ubuntu 24.04 read-only runner smoke (31 unique JSON records; final status remains NOT_READY). The report now explicitly warns that outbound probes/local listeners do not prove inbound public reachability or provider NAT/firewall mapping. A private RFC1918 address with Linux global scope is not represented as public reachability; missing IPv4 evidence remains WARNING rather than BLOCKED.


Latest permissions validation: GitHub Actions Run #194 / ID `47603260848` passed Bash syntax, ShellCheck, offline regression harness, and Ubuntu 24.04 read-only runner smoke (31 unique JSON records; final status remains NOT_READY). Sensitive SSH key paths must be regular files; SSH and WireGuard protected paths must be directories; malformed stat metadata produces WARNING. Coverage is limited to the selected paths, not a full filesystem audit.


Latest reporting validation: GitHub Actions Run #197 / ID `47603365424` passed Bash syntax, ShellCheck, offline regression harness, and Ubuntu 24.04 read-only runner smoke. Human mode now has a regression for readable report title, 31-record count, inbound-reachability warning, and NOT_READY verdict; JSON smoke checks valid structure and unique IDs. The critical gate is also tested not to abort independent inventory.


Latest root-path validation: GitHub Actions Run #200 / ID `47603520870` passed Bash syntax, ShellCheck, offline regression harness, non-root Ubuntu 24.04 smoke, and a `sudo` root-enabled smoke. Both smoke runs emitted valid JSON with 31 unique records; the root run verified `critical:root = PASS`, while the development verdict correctly remained `NOT_READY`. This is an ephemeral GitHub-hosted runner check, not a dedicated clean-image VM acceptance or VPS test.

Latest PR-head validation: GitHub Actions Run #202 / ID `47603587557` on head commit `0b8b736f02031364eba1375956f738ee48bd900c` completed successfully. Bash syntax, ShellCheck, isolated offline regression harness, non-root Ubuntu 24.04 read-only smoke, and root-enabled Ubuntu 24.04 read-only smoke all passed. This is GitHub-hosted runner evidence, not a clean-image VM acceptance or VPS deployment test. PR #1 remains Draft/Open/Unmerged; `main` and external infrastructure remain untouched.

Latest Firewall F16 regression: GitHub Actions Run #207 / ID `47603994726` on 2026-12-06 passed Bash syntax, ShellCheck, the isolated offline harness, and both non-root and root-enabled Ubuntu 24.04 read-only smoke tests. It covers the case where one firewall backend has an unknown state while other backends are root-limited; the aggregate verdict correctly remains WARNING rather than SKIPPED. This fixes verdict precedence only; firewall semantic analysis and the overall Preflight release gates remain incomplete. See [Preflight status](docs/PREFLIGHT-STATUS.md).
