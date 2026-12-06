#!/usr/bin/env python3
"""Validate WOW peer registry without third-party dependencies."""

import base64
import glob
import ipaddress
import json
import re
import sys

REQUIRED = {"id", "name", "platform", "public_key", "vpn_ip", "enabled"}
ALLOWED_PLATFORMS = {"android", "windows", "linux", "ios"}
FORBIDDEN_KEYS = {
    "private_key", "preshared_key", "secret", "password",
    "token", "access_token", "client_secret"
}
ID_RE = re.compile(r"^[a-z0-9-]{3,40}$")
ALLOWED_NETWORK = ipaddress.ip_network("10.77.0.0/24")


def validate_peer(path):
    with open(path, "r", encoding="utf-8") as handle:
        data = json.load(handle)

    if not isinstance(data, dict):
        raise ValueError("peer must be a JSON object")

    missing = REQUIRED - set(data)
    unknown = set(data) - REQUIRED
    forbidden = FORBIDDEN_KEYS.intersection(data)
    if missing:
        raise ValueError(f"missing fields: {sorted(missing)}")
    if unknown:
        raise ValueError(f"unknown fields: {sorted(unknown)}")
    if forbidden:
        raise ValueError(f"secret fields are forbidden: {sorted(forbidden)}")

    if not isinstance(data["id"], str) or not ID_RE.fullmatch(data["id"]):
        raise ValueError("id must match ^[a-z0-9-]{3,40}$")
    if not isinstance(data["name"], str) or not 1 <= len(data["name"]) <= 80:
        raise ValueError("name must contain 1..80 characters")
    if data["platform"] not in ALLOWED_PLATFORMS:
        raise ValueError("unsupported platform")
    if not isinstance(data["enabled"], bool):
        raise ValueError("enabled must be boolean")

    key = data["public_key"]
    if not isinstance(key, str):
        raise ValueError("public_key must be a string")
    try:
        decoded = base64.b64decode(key, validate=True)
    except Exception as exc:
        raise ValueError("public_key is not valid Base64") from exc
    if len(decoded) != 32 or base64.b64encode(decoded).decode("ascii") != key:
        raise ValueError("public_key must be canonical Base64 encoding of 32 bytes")

    try:
        interface = ipaddress.ip_interface(data["vpn_ip"])
    except ValueError as exc:
        raise ValueError("vpn_ip is not a valid interface address") from exc
    if interface.version != 4 or interface.network.prefixlen != 32:
        raise ValueError("vpn_ip must be an IPv4 /32 address")
    if interface.ip not in ALLOWED_NETWORK or interface.ip in {
        ALLOWED_NETWORK.network_address,
        ipaddress.ip_address("10.77.0.1"),
        ALLOWED_NETWORK.broadcast_address
    }:
        raise ValueError("vpn_ip must be a usable address inside 10.77.0.0/24")

    return data


def main():
    paths = sorted(p for p in glob.glob("peers/*.json") if p != "peers/schema.json")
    if not paths:
        print("PASS: no peer records yet; registry is empty")
        return 0

    seen_ids = set()
    seen_ips = set()
    seen_keys = set()
    failed = False

    for path in paths:
        try:
            peer = validate_peer(path)
            if peer["id"] in seen_ids:
                raise ValueError(f"duplicate peer id: {peer['id']}")
            if peer["vpn_ip"] in seen_ips:
                raise ValueError(f"duplicate VPN IP: {peer['vpn_ip']}")
            if peer["public_key"] in seen_keys:
                raise ValueError("duplicate public key")
            seen_ids.add(peer["id"])
            seen_ips.add(peer["vpn_ip"])
            seen_keys.add(peer["public_key"])
            print(f"PASS: {path}")
        except Exception as exc:
            failed = True
            print(f"FAIL: {path}: {exc}")

    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
