#!/usr/bin/env bash
# teardown.sh – destroy all GCP resources
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "⚠  This will destroy ALL infrastructure."
read -p "Are you sure? (y/N) " -n 1 -r
echo

if [[ $REPLY =~ ^[Yy]$ ]]; then
  cd "$PROJECT_ROOT/terraform"
  terraform destroy -auto-approve
  echo "✓ All resources destroyed."
else
  echo "Aborted."
fi
