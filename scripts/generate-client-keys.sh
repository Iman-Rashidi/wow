#!/usr/bin/env bash
set -euo pipefail

# Generates a client key pair locally. The private key is never uploaded.
command -v wg >/dev/null 2>&1 || {
  echo "ERROR: wireguard-tools (wg) is not installed." >&2
  exit 1
}

umask 077
KEY_DIR="${HOME}/.config/wow-vpn/keys"
mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"

read -r -p "Client ID (e.g. android-s23-ultra): " CLIENT_ID
if [[ ! "$CLIENT_ID" =~ ^[a-z0-9-]{3,40}$ ]]; then
  echo "ERROR: client ID must match ^[a-z0-9-]{3,40}$" >&2
  exit 1
fi

PRIVATE_FILE="$KEY_DIR/$CLIENT_ID.private"
PUBLIC_FILE="$KEY_DIR/$CLIENT_ID.public"

if [[ -e "$PRIVATE_FILE" || -e "$PUBLIC_FILE" ]]; then
  echo "ERROR: key files already exist; refusing to overwrite." >&2
  exit 1
fi

wg genkey > "$PRIVATE_FILE"
chmod 600 "$PRIVATE_FILE"
wg pubkey < "$PRIVATE_FILE" > "$PUBLIC_FILE"
chmod 644 "$PUBLIC_FILE"

echo
echo "Public key (safe to register in peers/<client-id>.json):"
cat "$PUBLIC_FILE"
echo
echo "Private key remains on this device at: $PRIVATE_FILE"
echo "Do not upload, message, or paste the private key."
