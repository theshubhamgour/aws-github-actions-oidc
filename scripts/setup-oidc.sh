#!/usr/bin/env bash
# CLI alternative to the console steps in docs/.
# Creates the GitHub OIDC provider (if missing) and the IAM role for this repo.
#
# Usage:
#   ./scripts/setup-oidc.sh <github-owner> <github-repo> [branch] [role-name]
# Example:
#   ./scripts/setup-oidc.sh theshubhamgour aws-github-actions-oidc main github-actions-oidc-demo-role

set -euo pipefail

OWNER="${1:?github owner required}"
REPO="${2:?github repo required}"
BRANCH="${3:-main}"
ROLE_NAME="${4:-github-actions-oidc-demo-role}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
PROVIDER_URL="token.actions.githubusercontent.com"
PROVIDER_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${PROVIDER_URL}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TMP_TRUST="$(mktemp)"
trap 'rm -f "$TMP_TRUST"' EXIT

echo "AWS account: ${ACCOUNT_ID}"

# 1. OIDC provider (one per AWS account)
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" >/dev/null 2>&1; then
  echo "OIDC provider already exists, skipping."
else
  echo "Creating OIDC provider..."
  # AWS does not validate the thumbprint for GitHub's provider, but the API still accepts one.
  aws iam create-open-id-connect-provider \
    --url "https://${PROVIDER_URL}" \
    --client-id-list "sts.amazonaws.com" \
    --thumbprint-list "6938fd4d98bab03faadb97b34396831e3780aea1" >/dev/null
fi

# 2. Trust policy locked to one repo + one branch
sed -e "s#<AWS_ACCOUNT_ID>#${ACCOUNT_ID}#" \
    -e "s#repo:theshubhamgour/aws-github-actions-oidc:ref:refs/heads/main#repo:${OWNER}/${REPO}:ref:refs/heads/${BRANCH}#" \
    "${SCRIPT_DIR}/../iam/trust-policy.json" > "$TMP_TRUST"

echo "Creating role ${ROLE_NAME}..."
aws iam create-role \
  --role-name "$ROLE_NAME" \
  --assume-role-policy-document "file://${TMP_TRUST}" \
  --description "Assumed by GitHub Actions in ${OWNER}/${REPO} (${BRANCH}) via OIDC" >/dev/null

# 3. Least-privilege permissions for the demo
aws iam put-role-policy \
  --role-name "$ROLE_NAME" \
  --policy-name "oidc-demo-permissions" \
  --policy-document "file://${SCRIPT_DIR}/../iam/permissions-policy.json"

ROLE_ARN="$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)"
echo
echo "Done. Add this as a repository variable named AWS_ROLE_ARN:"
echo "  ${ROLE_ARN}"
