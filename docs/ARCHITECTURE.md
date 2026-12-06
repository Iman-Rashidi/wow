# WOW Architecture — Independent VPN Gateway

## 1. Objective
Build and operate a self-managed VPN gateway. Public destination services must see the VPN server's egress IP rather than the user's home ISP public IP.

The home router and home internet connection are not part of the VPN server or public egress path.

## 2. Initial topology (single gateway)

```text
Android / Windows / Linux client
          |
          | encrypted VPN tunnel
          v
Independent VPS outside the home network
          |
          | forwarding + NAT
          v
      Public Internet
```

The VPS receives the client's tunnel connection and is also the initial egress gateway. Destination services see the VPS public egress IP. The hosting provider can still observe the source IP connecting to the VPS; the VPN does not hide that metadata from the provider or the access network.

## 3. Future multi-country topology

```text
Client
  |
  v
Entry gateway (country A)
  |
  | authenticated encrypted inter-gateway tunnel
  v
Exit gateway (country B)
  |
  v
Public Internet
```

This is a future option, not a Phase 1 requirement. It requires two independently hosted gateways and increases operational complexity. The exit gateway's public IP is visible to destination services. The entry gateway can observe the client's source IP; the exit gateway sees the entry gateway as its tunnel peer.

## 4. Client and tunnel plan (provisional)
- VPN IPv4 subnet: 10.77.0.0/24
- Android example: 10.77.0.2/32
- Laptop example: 10.77.0.3/32
- WireGuard is the initial protocol candidate.
- AmneziaWG UDP port and obfuscation parameters remain unselected until hosting and client compatibility are verified.
- No listening port is opened before the host, firewall, and deployment plan are approved.


## 4A. Android client — no-root requirement and system kill switch

The Android client MUST work on a stock, non-rooted Android device. Root access on the phone is neither required nor an accepted deployment prerequisite.

- Use a maintained Android VPN client that implements Android's `VpnService` API (for example, Hiddify for supported Xray profiles or an Amnezia/WireGuard-compatible client for supported tunnel profiles).
- The user grants the normal Android VPN connection permission through the system prompt. This is not root access.
- Enable Android **Always-on VPN** for the selected client.
- Enable **Block connections without VPN** where the Android/One UI version exposes this option. This OS-level lockdown is the primary client kill switch; do not rely solely on an app-level toggle.
- Configure a full-device tunnel. Split tunneling is disabled by default for the initial acceptance test.
- DNS must use the approved tunnel resolver. IPv6 must either traverse the tunnel correctly or be deliberately blocked without creating a direct-network bypass.
- If the VPN app is force-stopped, crashes, loses its server, or the tunnel is interrupted, verify that ordinary internet traffic remains blocked. Do not assume this from the setting alone.
- Verify that local-network access, captive portals, emergency connectivity, and Android system behavior are understood before enabling lockdown for everyday use. The user may need to disable lockdown temporarily to recover connectivity if the VPN profile is broken.
- Android menus vary by OS and One UI release; document the exact path only after checking the device's current version.

Initial Android acceptance tests:
1. With the tunnel connected, public IPv4 must show the VPS egress IP, not the home ISP IP.
2. DNS queries must use the approved resolver and must not escape through the local network.
3. IPv6 must not expose the local ISP route or address.
4. Disable the VPS tunnel while keeping the phone's Wi-Fi/mobile data enabled: public internet access must fail closed.
5. Force-stop the VPN client and repeat the fail-closed test.
6. Reboot the phone and verify Always-on VPN/lockdown behavior before considering the client accepted.

This design uses Android's supported VPN framework and OS lockdown; it does not require rooting, bootloader unlocking, custom firmware, or privileged shell access.

## 5. Hosting acceptance gates
A candidate host must be checked for:
- Actual total cost of EUR 0, including mandatory verification and possible temporary card authorization.
- Whether real-world identity, home address, phone, or payment details are required.
- Explicit permission for VPN/proxy workloads in its terms and acceptable-use policy.
- Public IPv4 availability and inbound UDP support.
- Egress bandwidth, traffic caps, idle suspension, reclamation, and uptime limitations.
- Region availability and the ability to select the required country.
- Recovery, backup, and account-closure process.

Reject a provider if its requirements conflict with the owner's privacy or zero-cost constraints. Never submit false information or attempt to bypass provider eligibility checks.

## 6. Network security gates
- Default-deny host firewall.
- No public SSH exposure where feasible; use an authenticated management overlay or provider console.
- Explicit forwarding and NAT rules, reviewed before activation.
- Block VPN-client access to cloud metadata endpoints and private control-plane ranges.
- Disable or restrict SMTP egress unless a documented requirement exists.
- Define full-tunnel IPv4 and IPv6 behavior; prevent IPv6 bypass.
- Use a controlled DNS resolver and verify DNS leak behavior.
- Configure and test client kill-switch behavior on Android and desktop.
- Test reconnect, server restart, route changes, and failure cases before production use.

## 7. Deployment gates
- Hosting candidate passes every acceptance gate above.
- Confirm OS, CPU architecture, package support, UDP routing, and firewall behavior.
- Review server hardening and rollback procedures.
- Verify client import and connectivity on Android and Windows/Linux.
- Run public-IP, DNS, IPv6, and kill-switch leak tests.
- Do not deploy until the owner approves the selected provider and exact resource configuration.

## 8. Non-goals and limitations
- No claim of perfect anonymity or zero logging by infrastructure providers.
- No promise that a free host will provide permanent uptime or unlimited traffic.
- No artificial workload to evade provider idle/reclamation policies.
- No paid resource creation without explicit owner approval.
- A single gateway hides the home ISP IP from destination websites, but not from the VPN host or the network carrying the client-to-gateway connection.
