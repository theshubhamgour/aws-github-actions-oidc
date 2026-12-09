# 03 – The GitHub Actions workflow, line by line

File: `.github/workflows/aws-oidc-demo.yml`

## Trigger

```yaml
on:
  workflow_dispatch:
```

Manual only, so the workflow doesn't fail on the first push before AWS is configured.
Add `push: branches: [main]` once setup is done.

## Permissions – the most important part

```yaml
permissions:
  id-token: write
  contents: read
```

- `id-token: write` lets the job request an OIDC token from GitHub. **Without it, OIDC can't work.**
- `contents: read` is needed for `actions/checkout`. Once you set `permissions:` explicitly,
  everything you don't list is set to `none`, so list what you need.

## Getting credentials

```yaml
- uses: aws-actions/configure-aws-credentials@v4
  with:
    role-to-assume: ${{ vars.AWS_ROLE_ARN }}
    role-session-name: gha-${{ github.run_id }}
    aws-region: ${{ vars.AWS_REGION || 'ap-south-1' }}
```

What the action does behind the scenes:

1. Requests a JWT from GitHub's OIDC provider with audience `sts.amazonaws.com`.
2. Calls `sts:AssumeRoleWithWebIdentity` with that JWT and the role ARN.
3. Exports `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_SESSION_TOKEN` as
   **temporary** environment variables for the rest of the job.

`role-session-name` shows up in CloudTrail, so including the run ID lets you trace every
AWS call back to the exact workflow run.

> Check the action's releases page for a newer major version before using this in production.

## Proof steps

```yaml
- run: aws sts get-caller-identity
```

Output contains `assumed-role/github-actions-oidc-demo-role/gha-<run_id>` → temporary role credentials.

```yaml
- run: aws s3 ls
```

Allowed by the permissions policy.

```yaml
- run: aws s3 mb "s3://oidc-demo-should-fail-..."
```

Not allowed → `AccessDenied`. The step treats this failure as success, and fails the job if
the bucket *is* created (meaning the role is over-permissioned).

## See the token claims yourself (optional, for learning)

Add this step temporarily to print the claims (not the signature) of the OIDC token:

```yaml
- name: Show OIDC token claims
  run: |
    TOKEN=$(curl -s -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
      "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=sts.amazonaws.com" | jq -r .value)
    echo "$TOKEN" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null | jq '{sub, aud, repository, ref, workflow, run_id}'
```

The `sub` and `aud` you see are exactly what the trust policy checks. Remove the step afterwards.
