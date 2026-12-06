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


## Candidate C: Openworld
Official pages reviewed on 2026-12-06:
- https://openworld.eu.org/
- https://openworld.eu.org/faq
- https://openworld.eu.org/tos
- https://openworld.eu.org/privacy

Claims on the provider's pages:
- Free tier is described as permanent, with a 7-day lease that must be renewed once every 24 hours; an unrenewed instance is automatically suspended.
- FAQ describes root SSH access, full systemd access, and running ordinary Linux workloads including proxies.
- Network is described as NAT IPv4 plus a dedicated public IPv6 address.
- The landing page says no card is required and Discord is required to get started. It does not establish that no phone or other Discord-account verification will be requested.
- Published privacy policy says it collects username/email, account activity, IP/browser/device/session data, assigned server IPs, resource usage and control-panel activity; it also uses Discord OAuth.
- Terms prohibit open proxies and VPNs for malicious purposes, but do not explicitly confirm that a private personal VPN is permitted.
- Public UDP reachability, NAT port-forwarding details, resource quotas, bandwidth limits, regions, uptime commitment and host legal identity still require verification.

Technical and policy concerns:
- IPv6-only public ingress may not be reachable from every client network; the NAT IPv4 path must have documented inbound port forwarding and UDP support for the chosen protocol.
- Daily renewal and automatic suspension make the service unsuitable as a dependable always-on gateway unless the operational renewal model is acceptable.
- The VPN clause is not an explicit personal-VPN authorization. Do not infer permission from the absence of a blanket ban.
- Discord OAuth and the provider's collection of IP/device/session data may not meet the owner's privacy threshold.

Status: HOLD — a possible test-only candidate pending written confirmation of private personal VPN use, inbound UDP/port-forwarding behavior, resource quotas, legal operator identity, and whether account signup requires any phone/identity verification. No registration or deployment.

