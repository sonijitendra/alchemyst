#!/usr/bin/env bash
# deploy-all.sh – deploy the III inference stack to GCP VMs
# Usage: ./scripts/deploy-all.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "╔══════════════════════════════════════════════╗"
echo "║  III Distributed Inference – Deployment      ║"
echo "╚══════════════════════════════════════════════╝"

# ── Read Terraform outputs ─────────────────────────────
cd "$PROJECT_ROOT/terraform"
GATEWAY_IP=$(terraform output -raw api_gateway_public_ip)
INFERENCE_IP=$(terraform output -raw worker_inference_internal_ip)
ROUTER_IP=$(terraform output -raw worker_router_internal_ip)
SSH_USER=$(terraform output -raw ssh_user 2>/dev/null || echo "deploy")

echo ""
echo "→ Gateway  (public):  $GATEWAY_IP"
echo "→ Inference (private): $INFERENCE_IP"
echo "→ Router   (private): $ROUTER_IP"
echo ""

# ── Deploy to each VM ──────────────────────────────────
for target in gateway inference router; do
  echo "── Deploying $target ──────────────────────────"
  bash "$SCRIPT_DIR/deploy-${target}.sh"
  echo ""
done

echo "✓ All workers deployed."
echo "  API available at: http://${GATEWAY_IP}:8000/docs"
echo "  Health check:     curl http://${GATEWAY_IP}:8000/health"
