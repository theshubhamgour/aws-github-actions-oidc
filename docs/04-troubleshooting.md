# 04 – Troubleshooting

## "Credentials could not be loaded" / "ACTIONS_ID_TOKEN_REQUEST_URL" not found

The job can't request an OIDC token.

- Add to the workflow (top level or job level):
  ```yaml
  permissions:
    id-token: write
    contents: read
  ```
- Workflows triggered from **forks** don't get `id-token: write` on pull requests – that's a GitHub safety feature.

## "Not authorized to perform sts:AssumeRoleWithWebIdentity"

The token's claims don't match the trust policy.

1. Check the `sub` in the trust policy: owner, repo and branch must match exactly (case matters).
2. Check what triggered the run:
   - PR → `repo:OWNER/REPO:pull_request`
   - Job with `environment: X` → `repo:OWNER/REPO:environment:X`
   - Tag → `repo:OWNER/REPO:ref:refs/tags/TAG`
3. Confirm `aud` is `sts.amazonaws.com` in both the provider and the trust policy.
4. Print the token claims (see [03-github-workflow.md](03-github-workflow.md#see-the-token-claims-yourself-optional-for-learning)) and compare.

## "No OpenIDConnect provider found in your account for https://token.actions.githubusercontent.com"

- The provider doesn't exist in **this** account, or
- The trust policy's `Principal.Federated` has the wrong account ID.

## `role-to-assume` is empty / "Input required and not supplied"

- `AWS_ROLE_ARN` isn't set, or it was created as a **secret** while the workflow reads `vars.AWS_ROLE_ARN`.
  Create it under the **Variables** tab.

## `AccessDenied` on a step that should work

The trust policy is fine (you got credentials) — the **permissions policy** is missing the action.
Check CloudTrail for the denied event to see the exact action and resource.

## The "denied action" step failed the job

The bucket was created, meaning the role has more permissions than `iam/permissions-policy.json`.
Check for extra managed policies attached to the role (e.g. `AmazonS3FullAccess`).
