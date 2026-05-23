#!/usr/bin/env bash
# Deploy the inference worker service
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT/terraform"
SSH_USER="deploy"
VM_NAME="iii-worker-inference"
ZONE="us-central1-a"

echo "→ Deploying inference worker ..."

# Copy application code (via gateway as jump host)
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

  # Install and start systemd service
  sudo cp ~/systemd/iii-worker-inference.service /etc/systemd/system/
  sudo systemctl daemon-reload
  sudo systemctl enable --now iii-worker-inference
  sudo systemctl restart iii-worker-inference
"

echo "✓ Inference worker deployed."
