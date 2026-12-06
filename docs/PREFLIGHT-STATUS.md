# Preflight implementation status

**Branch:** `feature/preflight-foundation-2026-12-06`  
**Current version:** `0.1.0-dev`  
**State:** incomplete development foundation; not approved for VPS deployment.

## Implemented in this branch

- Read-only Bash report foundation.
- Critical checks for effective root, OS family, systemd runtime/state, architecture, and baseline utilities.
- Systemd exit status is captured separately from stdout so `degraded` is not overwritten by an `unknown` fallback.
- `running`, `degraded`, `starting`, `stopping`, `offline`, and unrecognized states are reported separately.
- Independent baseline inventory for memory, logical CPU count, and root filesystem capacity.
- A failed critical check does not immediately terminate independent checks.
- Final verdict is deliberately hard-coded to `NOT_READY` until the remaining audit phases and tests exist.
- Exit code is deliberately non-zero (`2`) while this is a partial implementation.

## Not implemented yet

- IPv4/IPv6 addressing and route checks.
- DNS and bounded HTTPS/TCP/UDP probes.
- Firewall aggregation and backend parsers (F1–F16 reviewed in conversation, not yet integrated into this file).
- SSH and listening-service/port inventory.
- APT/unattended-upgrades checks (U1–U5 reviewed in conversation, not yet integrated).
- Permissions and ownership audit.
- Machine-readable JSON output.
- Isolated PATH-stub test harness.
- Full static analysis and clean Ubuntu VM validation.

## Safety contract

This script must remain read-only. It must not install packages, change firewall/DNS/routes, start or stop services, create users, generate keys, write system configuration, or download and execute installers.

Do not interpret this version as a server readiness check. It is an initial code foundation only. Do not run it on a production host as an approval gate.

## Next implementation order

1. Review and finalize Systemd behavior.
2. Implement IPv4 classification without equating a global-scope address with proven public reachability.
3. Implement file ownership/mode/symlink checks without incorrectly rejecting a valid `sshd_config` mode of 0644.
4. Integrate Firewall and Updates only from the reviewed source blocks, preserving the documented limitations and F16/U1–U5 behavior.
5. Add isolated PATH stubs for command-dependent checks.
6. Run `bash -n`, ShellCheck when available, the harness, and a clean Ubuntu 24.04 VM test.
7. Only then consider a release candidate and update the main branch after review.
