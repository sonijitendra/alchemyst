#!/usr/bin/env bash
# Deploy the API gateway service
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT/terraform"
GATEWAY_IP=$(terraform output -raw api_gateway_public_ip)
INFERENCE_IP=$(terraform output -raw worker_inference_internal_ip)
ROUTER_IP=$(terraform output -raw worker_router_internal_ip)
SSH_USER="deploy"
VM_NAME="iii-api-gateway"
ZONE="us-central1-a"

echo "→ Deploying API gateway to $GATEWAY_IP ..."

# Copy application code
gcloud compute scp --recurse \
  "$PROJECT_ROOT/app/" \
  "$PROJECT_ROOT/systemd/" \
  "${SSH_USER}@${VM_NAME}:~/" \
  --zone="$ZONE"

# Install dependencies and configure service
gcloud compute ssh "${SSH_USER}@${VM_NAME}" --zone="$ZONE" --command="
  sudo apt-get update -qq && sudo apt-get install -y -qq python3-pip python3-venv
  python3 -m venv ~/venv
  ~/venv/bin/pip install -r ~/app/requirements.txt

  # Configure environment
  sudo tee /etc/default/iii-api-gateway > /dev/null <<EOF
INFERENCE_WORKER_URL=http://${INFERENCE_IP}:8001
ROUTER_WORKER_URL=http://${ROUTER_IP}:8002
EOF

  # Install and start systemd service
  sudo cp ~/systemd/iii-api-gateway.service /etc/systemd/system/
  sudo systemctl daemon-reload
  sudo systemctl enable --now iii-api-gateway
  sudo systemctl restart iii-api-gateway
"

echo "✓ API gateway deployed."
