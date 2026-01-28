#!/bin/bash
set -e

# Install dependencies
apt-get update
apt-get install -y ca-certificates curl gnupg jq

# Install Netbird
curl -fsSL https://pkgs.netbird.io/debian/public.key | gpg --dearmor -o /usr/share/keyrings/netbird-archive-keyring.gpg
echo 'deb [signed-by=/usr/share/keyrings/netbird-archive-keyring.gpg] https://pkgs.netbird.io/debian stable main' | tee /etc/apt/sources.list.d/netbird.list
apt-get update
apt-get install -y netbird

# Allow IP forwarding for exit node functionality
sysctl -w net.ipv4.ip_forward=1
echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf

# Install systemd unit to run netbird down on shutdown (graceful disconnect)
cat > /etc/systemd/system/netbird-graceful-shutdown.service << 'SHUTDOWN_EOF'
[Unit]
Description=Run netbird down on server shutdown for graceful mesh disconnect
DefaultDependencies=no
Before=shutdown.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
ExecStop=/usr/bin/netbird down
TimeoutStopSec=30

[Install]
WantedBy=multi-user.target
SHUTDOWN_EOF
systemctl daemon-reload
systemctl enable netbird-graceful-shutdown.service
systemctl start netbird-graceful-shutdown.service

# Connect to Netbird
sleep 10
netbird up --setup-key "${netbird_setup_key}" --rosenpass-permissive

# Wait for Netbird to be fully connected
echo "Waiting for Netbird connection..."
for i in {1..30}; do
  if netbird status | grep -q "Connected"; then
    echo "Netbird connected successfully"
    break
  fi
  sleep 2
done

# Set hostname to match server name with unique suffix
HOSTNAME="${server_name}-${server_suffix_hex}"
hostnamectl set-hostname "$HOSTNAME"

# Query NetBird API to get this peer's ID
echo "Querying NetBird API for peer ID..."
PEER_ID=$(curl -s -X GET "https://api.netbird.io/api/peers?name=$HOSTNAME" \
  -H "Accept: application/json" \
  -H "Authorization: Token ${netbird_api_token}" | \
  jq -r '.[0].id')

if [ -z "$PEER_ID" ] || [ "$PEER_ID" == "null" ]; then
  echo "ERROR: Could not find peer ID for hostname $HOSTNAME"
  exit 1
fi

echo "Found peer ID: $PEER_ID"

# Prepare distribution groups array
GROUPS_JSON="[]"
if [ -n "${netbird_distribution_groups}" ]; then
  GROUPS_JSON=$(echo "${netbird_distribution_groups}" | jq -R 'split(",") | map(gsub("^\\s+|\\s+$";""))')
fi

# Create exit node route via API
echo "Creating exit node route..."
curl -X POST https://api.netbird.io/api/routes \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -H "Authorization: Token ${netbird_api_token}" \
  --data-raw "{
    \"description\": \"Exit node for ${server_name}-${server_suffix_hex}\",
    \"network_id\": \"exit-node-${server_name}-${server_suffix_hex}\",
    \"enabled\": true,
    \"peer\": \"$PEER_ID\",
    \"network\": \"0.0.0.0/0\",
    \"metric\": 9999,
    \"masquerade\": true,
    \"groups\": $GROUPS_JSON,
    \"keep_route\": true,
    \"skip_auto_apply\": true
  }"

echo "Exit node configuration completed successfully!"
