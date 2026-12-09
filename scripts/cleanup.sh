#!/usr/bin/env bash
# Removes everything setup-oidc.sh created.
# Usage: ./scripts/cleanup.sh [role-name] [--delete-provider]
# Only pass --delete-provider if no other repo/role uses the GitHub OIDC provider.

set -euo pipefail

ROLE_NAME="${1:-github-actions-oidc-demo-role}"
DELETE_PROVIDER="${2:-}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
PROVIDER_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"

echo "Deleting inline policy and role ${ROLE_NAME}..."
aws iam delete-role-policy --role-name "$ROLE_NAME" --policy-name "oidc-demo-permissions" || true
aws iam delete-role --role-name "$ROLE_NAME"

if [ "$DELETE_PROVIDER" = "--delete-provider" ]; then
  echo "Deleting OIDC provider..."
  aws iam delete-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN"
fi

echo "Cleanup complete."
