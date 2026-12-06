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
- Control plane: this private GitHub repository and validation workflows.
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
The repository contains the GitOps skeleton and peer-registry validation. No server is provisioned and no tunnel is active. The next phase is hosting feasibility research; no cloud resource should be created during that phase.

## Validation
Run locally:

```bash
python3 scripts/validate-peers.py
```

GitHub Actions runs the same validation on pushes and pull requests.
