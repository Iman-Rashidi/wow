# Security Policy and Design Constraints

## Key custody
- Generate each client's WireGuard key pair on that client.
- Keep client private keys in the operating system's protected local storage.
- Publish only the public key and assigned tunnel IP in `peers/*.json`.
- Generate the server private key on the server; do not copy it into GitHub.
- Never paste private keys, recovery codes, API tokens, or cloud credentials into issues, chat, commits, or workflow logs.

## GitHub Actions
- Validation workflows are read-only and receive only `contents: read`.
- No deployment credentials are configured in Phase 1.
- Third-party Actions should be pinned to full commit SHAs.

## Network security requirements for later phases
- Default-deny host firewall.
- No public SSH; administration only through an authenticated private overlay.
- Explicit forwarding and NAT rules, reviewed before activation.
- Block access from VPN clients to cloud metadata endpoints and private control-plane ranges.
- Disable or restrict SMTP egress unless a documented requirement exists.
- Full-tunnel IPv4/IPv6 behavior and DNS leak tests.
- Kill-switch behavior must be tested on every client platform.

## Provider compliance
Do not use synthetic CPU, network, or memory load to evade provider idle/reclamation policies. Use documented monitoring, backups, and provider-supported recovery procedures.
