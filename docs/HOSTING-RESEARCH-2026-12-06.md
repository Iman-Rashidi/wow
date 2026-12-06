# WOW Hosting Feasibility Review — 2026-12-06

## Decision
No hosting candidate is approved for deployment yet. Do not register, provision, or install VPN software until the provider's identity, privacy terms, acceptable-use policy, network requirements, and zero-cost conditions are verified.

## Candidate A: GratisVPS
Official pages reviewed:
- https://gratisvps.net/
- https://gratisvps.net/get-started.html
- https://gratisvps.net/terms.html
- https://gratisvps.net/acceptable-use.html
- https://gratisvps.net/privacy.html

Claims on the provider's pages:
- Free plan advertised for one year.
- 2 vCPU, 2 GB RAM, 40 GB NVMe, 5 TB monthly traffic.
- Shared IPv4 and IPv6; Germany is listed as a location.
- Registration claims to require only an email, with no card, phone, or identity check.
- No uptime guarantee; shared hardware/network and automatic deletion at the end of the free term.

Policy concern:
- The AUP prohibits "Proxy, VPN or Tor exit services that anonymize abusive traffic" and reselling/sharing the free server. It does not clearly grant permission for a personal VPN gateway.
- Because the proposed WOW gateway routes user traffic, obtain explicit written permission from the provider before deploying any VPN/tunnel service.
- Shared IP reputation and lack of an uptime guarantee are material limitations.

Status: HOLD — potentially eligible only after provider identity and privacy details are independently checked and written permission for a private personal VPN is obtained. Do not deploy based only on marketing claims.

## Candidate B: VPSFree.io
Official pages reviewed:
- https://vpsfree.io/
- https://vpsfree.io/terms
- https://vpsfree.io/acceptable-use
- https://vpsfree.io/privacy

Claims on the provider's pages:
- Free tier is a 10-day renewable LXC container, 192 MB RAM, 3 GB disk, 100 GB bandwidth, shared IPv4 with port forwarding, Amsterdam location.
- Registration claims to require email only, no card, and no KYC.
- Free service has no uptime guarantee and requires repeated sponsor steps to renew.

Disqualifying issues:
- The AUP explicitly states that VPN, proxy, and tunnel software (including WireGuard, OpenVPN, Xray/V2Ray, sing-box, Hysteria, Shadowsocks and SSH tunnels) is prohibited on all free servers, including personal use.
- The terms page contains unresolved template placeholders for the legal entity, registered address, age requirement, deletion grace period, jurisdiction, and liability details.
- Shared IPv4/port forwarding and low resource limits are unsuitable for the intended primary gateway.

Status: REJECT — VPN use is explicitly prohibited on the free tier.

## Current conclusion
The strict combination of:
1. EUR 0 ongoing cost,
2. no home address, phone, identity document, or payment card,
3. permission to run a private VPN gateway,
4. public/reachable network endpoint with required UDP or an explicitly supported alternative,
5. acceptable bandwidth and reliable availability,

has not yet been verified in a provider.

No account has been created and no server has been provisioned. Do not use false registration details or attempt to evade provider eligibility or AUP restrictions.

## Next gate
Continue researching providers whose published terms explicitly permit a personal VPN on a free tier. If no such provider can be verified, present the trade-off to the owner rather than silently switching to a paid service or weakening privacy requirements.
