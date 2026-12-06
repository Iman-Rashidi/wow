# WOW — Personal VPN Infrastructure

Private, GitOps-managed, multi-device VPN infrastructure.

## Security invariants
- Client private keys are generated and retained on the client device.
- The repository stores public keys and non-secret desired-state metadata only.
- Server private keys are generated on the server and never committed.
- GitHub Actions performs validation only; it does not deploy or access infrastructure.
- No workflow secrets are required in Phase 1.
- No artificial workload is used to evade a cloud provider's idle-resource policies.

## Planned architecture
- Control plane: this private GitHub repository and validation workflows.
- Device tunnel: WireGuard-compatible clients; AmneziaWG support is a later compatibility gate.
- Gateways: only provider-approved, Always Free-eligible compute resources.
- Administration: private Tailscale network; SSH is not exposed publicly.
- Optional fallback transport: evaluated separately after protocol, routing, and provider-policy review.

## Repository layout
- `.github/workflows/`: CI validation.
- `peers/`: public client keys and non-secret peer metadata.
- `templates/`: examples only; never put live private keys here.
- `scripts/`: local validation utilities.
- `docs/`: architecture and security decisions.

## Phase 1
This repository currently establishes the GitOps skeleton and validates peer registry JSON. No server is provisioned and no tunnel is active.

## Validation
Run locally:

```bash
python3 scripts/validate-peers.py
```

GitHub Actions runs the same validation on pushes and pull requests.

## Important limitations
"Always Free" is subject to Oracle's published eligibility, capacity, usage, and reclamation terms. Availability in a specific home region is not guaranteed. Never create paid resources unless explicitly approved.
