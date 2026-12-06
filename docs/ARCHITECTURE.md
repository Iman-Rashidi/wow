# WOW Architecture — Initial Record

## Components
1. GitOps control plane: private GitHub repository.
2. Client endpoints: Android and Windows/Linux.
3. Gateway data plane: provider-approved Always Free compute, if available.
4. Private administration: Tailscale or an equivalent authenticated overlay.
5. VPN transport: WireGuard-compatible tunnel; AmneziaWG compatibility is a validation item, not assumed.
6. Optional fallback transport: separately reviewed Xray deployment. It must not be represented as a guaranteed substitute for a VPN gateway.

## Network plan (provisional)
- VPN IPv4 subnet: 10.77.0.0/24
- Android example: 10.77.0.2/32
- Laptop example: 10.77.0.3/32
- AmneziaWG UDP port proposal: 32304/udp (not opened until server firewall review)

## Deployment gates
- Verify provider eligibility, regional capacity, network egress limits, and reclamation terms.
- Verify architecture and package support on ARM64 Ubuntu 24.04.
- Review the interaction between TCP/443 SNI routing, Nginx stream preread, and Xray Reality before selecting a deployment topology.
- Do not expose management interfaces publicly.
- Do not deploy until the firewall and rollback plan are reviewed.

## Non-goals
- No artificial workload to evade provider reclaim rules.
- No claim of perfect anonymity or guaranteed zero logging by infrastructure providers.
- No paid resource creation without explicit owner approval.
