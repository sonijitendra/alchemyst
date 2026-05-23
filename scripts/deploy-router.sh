#!/usr/bin/env bash
# Deploy the router worker service
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT/terraform"
INFERENCE_IP=$(terraform output -raw worker_inference_internal_ip)
SSH_USER="deploy"
VM_NAME="iii-worker-router"
ZONE="us-central1-a"

echo "→ Deploying router worker ..."

# Copy application code
gcloud compute scp --recurse \
  "$PROJECT_ROOT/app/" \
  "$PROJECT_ROOT/systemd/" \
  "${SSH_USER}@${VM_NAME}:~/" \
  --zone="$ZONE" --internal-ip

# Install dependencies and configure service
gcloud compute ssh "${SSH_USER}@${VM_NAME}" --zone="$ZONE" --internal-ip --command="
  sudo apt-get update -qq && sudo apt-get install -y -qq python3-pip python3-venv
  python3 -m venv ~/venv
  ~/venv/bin/pip install -r ~/app/requirements.txt

  # Configure environment
  sudo tee /etc/default/iii-worker-router > /dev/null <<EOF
INFERENCE_WORKER_URL=http://${INFERENCE_IP}:8001
EOF

  # Install and start systemd service
  sudo cp ~/systemd/iii-worker-router.service /etc/systemd/system/
  sudo systemctl daemon-reload
  sudo systemctl enable --now iii-worker-router
  sudo systemctl restart iii-worker-router
"

echo "✓ Router worker deployed."
