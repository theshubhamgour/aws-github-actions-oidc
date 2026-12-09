# 02 – Create the IAM role for GitHub Actions

A role has two policies. Understanding the difference is the key to this whole topic:

| Policy | Question it answers | File in this repo |
|---|---|---|
| **Trust policy** | *Who* can assume this role? | `iam/trust-policy.json` |
| **Permissions policy** | *What* can they do once they have it? | `iam/permissions-policy.json` |

## Console

1. **IAM** → **Roles** → **Create role**.
2. **Trusted entity type:** Web identity.
3. **Identity provider:** `token.actions.githubusercontent.com`
4. **Audience:** `sts.amazonaws.com`
5. **GitHub organization:** your username or org, e.g. `theshubhamgour`.
6. **GitHub repository:** `aws-github-actions-oidc` (leaving it blank allows *all* repos — don't).
7. **GitHub branch:** `main` (leaving it blank allows *any* branch).
8. **Next** → skip attaching managed policies → **Next**.
9. **Role name:** `github-actions-oidc-demo-role` → **Create role**.
10. Open the role → **Permissions** → **Add permissions** → **Create inline policy** → **JSON** →
    paste `iam/permissions-policy.json` → name it `oidc-demo-permissions` → **Create policy**.
11. Copy the **ARN** from the role summary.

## Verify the trust policy

Role → **Trust relationships**. It should look like this (with your account ID):

```json
{
  "Effect": "Allow",
  "Principal": {
    "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
  },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:theshubhamgour/aws-github-actions-oidc:ref:refs/heads/main"
    }
  }
}
```

The console may generate `StringLike` for `sub`. That's fine as long as the value has **no
wildcards** (or only the ones you deliberately want, like `ref:refs/heads/release/*`).

## Why the demo permissions are so small

The workflow only needs to prove two things on camera:

- `aws s3 ls` **works** → `s3:ListAllMyBuckets` is allowed.
- `aws s3 mb` **fails** → creating buckets is not allowed.

In a real pipeline, give the role exactly what the deploy needs (e.g. `s3:PutObject` on one
bucket, `ecr:*` push actions on one repo, `ecs:UpdateService` on one service).

## Multiple branches or environments

Use `StringLike` with a list:

```json
"StringLike": {
  "token.actions.githubusercontent.com:sub": [
    "repo:OWNER/REPO:ref:refs/heads/main",
    "repo:OWNER/REPO:environment:staging"
  ]
}
```

Better still for production: a **separate role** per environment, each with its own permissions.
