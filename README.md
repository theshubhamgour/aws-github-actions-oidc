# GitHub Actions → AWS without access keys (OIDC)

Deploy from GitHub Actions to AWS **without storing a single AWS access key** in GitHub.
GitHub proves *which repo and branch* a workflow run comes from, and AWS hands that run
**temporary credentials that expire automatically**.

> Companion repo for the AWS IAM series on the **Shubham Gour Tech** YouTube channel.

---

## Table of contents

1. [The problem with access keys](#1-the-problem-with-access-keys)
2. [How OIDC federation works](#2-how-oidc-federation-works)
3. [Repository structure](#3-repository-structure)
4. [Prerequisites](#4-prerequisites)
5. [Setup – AWS Console (step by step)](#5-setup--aws-console-step-by-step)
6. [Setup – AWS CLI (alternative)](#6-setup--aws-cli-alternative)
7. [Configure the GitHub repository](#7-configure-the-github-repository)
8. [Run the workflow and verify](#8-run-the-workflow-and-verify)
9. [Understanding the trust policy](#9-understanding-the-trust-policy)
10. [Troubleshooting](#10-troubleshooting)
11. [Security best practices](#11-security-best-practices)
12. [Cleanup](#12-cleanup)
13. [References](#13-references)

---

## 1. The problem with access keys

The "old way":

1. Create an IAM user for the pipeline.
2. Generate an access key + secret key.
3. Paste them into GitHub Secrets.

Why this is risky:

| Problem | Impact |
|---|---|
| **Long-lived** | Keys work until someone manually rotates or deletes them – often never. |
| **Copied to another system** | One more place they can leak from (logs, forks, compromised tokens, ex-employees). |
| **Not tied to a workflow** | Anyone who gets the key can use it from anywhere, not just your pipeline. |
| **Rotation is manual** | Rotate in IAM, update GitHub, hope nothing breaks. |

## 2. How OIDC federation works

```
┌──────────────────────┐   1. Request OIDC token      ┌──────────────────────────┐
│  GitHub Actions job  │ ───────────────────────────▶ │  GitHub OIDC provider    │
│  (repo X, branch Y)  │ ◀─────────────────────────── │  token.actions.github... │
└──────────┬───────────┘   2. Signed JWT (repo, branch, └──────────────────────────┘
           │                  workflow, run id ...)
           │ 3. AssumeRoleWithWebIdentity (JWT + role ARN)
           ▼
┌──────────────────────┐   4. Verify signature + check trust policy conditions
│      AWS STS         │      (aud = sts.amazonaws.com, sub = repo:X:ref:refs/heads/Y)
└──────────┬───────────┘
           │ 5. Temporary credentials (default: 1 hour)
           ▼
┌──────────────────────┐
│  Job calls AWS APIs  │   Only what the role's permissions allow
└──────────────────────┘
```

In simple words:

1. **You tell AWS, "I trust GitHub's identity provider."** (OIDC provider in IAM – once per account)
2. **You create a role that only a specific repo + branch can assume.** (trust policy conditions)
3. **When the pipeline runs, that specific run proves its identity**, and AWS returns temporary credentials.

> AWS doesn't trust GitHub in general. It trusts **one repo, one branch**, and gives it
> credentials that expire on their own.

## 3. Repository structure

```
.
├── .github/workflows/aws-oidc-demo.yml   # The demo workflow (manual trigger)
├── iam/
│   ├── trust-policy.json                  # Who can assume the role (repo + branch lock)
│   └── permissions-policy.json            # What the role can do (least privilege)
├── scripts/
│   ├── setup-oidc.sh                      # CLI setup (alternative to console)
│   └── cleanup.sh                         # Remove everything
└── docs/
    ├── 01-create-oidc-provider.md
    ├── 02-create-iam-role.md
    ├── 03-github-workflow.md
    ├── 04-troubleshooting.md
    └── 05-security-best-practices.md
```

## 4. Prerequisites

- An AWS account and an IAM user/role with permission to manage IAM (identity providers, roles, policies).
- This repository (or your fork) on GitHub.
- *(CLI path only)* AWS CLI v2 configured locally: `aws sts get-caller-identity` should work.

## 5. Setup – AWS Console (step by step)

### Step 1 – Add GitHub as an identity provider (once per AWS account)

IAM → **Identity providers** → **Add provider**

| Field | Value |
|---|---|
| Provider type | **OpenID Connect** |
| Provider URL | `https://token.actions.githubusercontent.com` |
| Audience | `sts.amazonaws.com` |

Click **Add provider**.

> AWS no longer relies on a thumbprint for GitHub's provider (it uses its own trusted CA library),
> so you don't need to calculate one. Details: [docs/01-create-oidc-provider.md](docs/01-create-oidc-provider.md)

### Step 2 – Create the IAM role

IAM → **Roles** → **Create role** → **Web identity**

| Field | Value |
|---|---|
| Identity provider | `token.actions.githubusercontent.com` |
| Audience | `sts.amazonaws.com` |
| GitHub organization | `theshubhamgour` (your username/org) |
| GitHub repository | `aws-github-actions-oidc` |
| GitHub branch | `main` |

**Permissions:** for this demo, create an inline policy from
[`iam/permissions-policy.json`](iam/permissions-policy.json) (only `s3:ListAllMyBuckets`).
Do **not** attach `AdministratorAccess`.

**Role name:** `github-actions-oidc-demo-role` → **Create role** → copy the **Role ARN**.

Open the role → **Trust relationships** and confirm it matches
[`iam/trust-policy.json`](iam/trust-policy.json). Details: [docs/02-create-iam-role.md](docs/02-create-iam-role.md)

## 6. Setup – AWS CLI (alternative)

```bash
chmod +x scripts/*.sh
./scripts/setup-oidc.sh theshubhamgour aws-github-actions-oidc main github-actions-oidc-demo-role
```

The script creates the provider (if missing), the role with the repo/branch-locked trust
policy, attaches the least-privilege inline policy, and prints the role ARN.

## 7. Configure the GitHub repository

The role ARN is **not a secret** (knowing it doesn't let anyone assume the role), so store it
as a **variable**, not a secret:

Repo → **Settings** → **Secrets and variables** → **Actions** → **Variables** tab → **New repository variable**

| Name | Value |
|---|---|
| `AWS_ROLE_ARN` | `arn:aws:iam::<ACCOUNT_ID>:role/github-actions-oidc-demo-role` |
| `AWS_REGION` *(optional)* | e.g. `ap-south-1` (default used if not set) |

Now look at the **Secrets** tab: it's empty. That's the whole point.

## 8. Run the workflow and verify

Repo → **Actions** → **AWS OIDC demo (no access keys)** → **Run workflow** (branch `main`).

Expected output:

| Step | Expected result |
|---|---|
| Configure AWS credentials via OIDC | ✅ Credentials loaded |
| Who am I? | `arn:aws:sts::<ACCOUNT_ID>:assumed-role/github-actions-oidc-demo-role/gha-<run_id>` |
| Allowed action – list S3 buckets | ✅ Lists buckets (or empty output) |
| Denied action – create a bucket | `AccessDenied` → step prints "AccessDenied as expected" |

The `assumed-role/...` ARN proves the job used **temporary role credentials**, not a user's keys.
The denied step proves the role can only do what you allowed.

Want it on every push? Add this under `on:` in the workflow:

```yaml
  push:
    branches: [main]
```

Full walkthrough of the workflow file: [docs/03-github-workflow.md](docs/03-github-workflow.md)

## 9. Understanding the trust policy

```json
"Condition": {
  "StringEquals": {
    "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
    "token.actions.githubusercontent.com:sub": "repo:theshubhamgour/aws-github-actions-oidc:ref:refs/heads/main"
  }
}
```

| Claim | Meaning |
|---|---|
| `aud` | The token was issued **for AWS STS** (not some other service). |
| `sub` | The token comes from **this repo**, running on **this branch**. |

Common `sub` formats:

| Trigger | `sub` value |
|---|---|
| Push / dispatch on a branch | `repo:OWNER/REPO:ref:refs/heads/BRANCH` |
| Tag | `repo:OWNER/REPO:ref:refs/tags/TAG` |
| Pull request | `repo:OWNER/REPO:pull_request` |
| Job with `environment:` | `repo:OWNER/REPO:environment:ENV_NAME` |

> ⚠️ Never use `repo:*` or `repo:OWNER/*`. That lets **every** repo (or every repo of that owner)
> assume your role.

## 10. Troubleshooting

| Error | Cause / fix |
|---|---|
| `Credentials could not be loaded` / `ACTIONS_ID_TOKEN_REQUEST_URL` missing | Add `permissions: id-token: write` to the workflow. |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | `sub` mismatch – check owner, repo, branch spelling and case. |
| Works on `main`, fails on PRs | Expected – PR runs have `sub = repo:OWNER/REPO:pull_request`. |
| Fails after adding `environment: prod` | `sub` becomes `repo:OWNER/REPO:environment:prod` – update the trust policy. |
| `No OpenIDConnect provider found` | Provider missing in this account, or wrong account ID in the trust policy. |
| `role-to-assume` is empty | `AWS_ROLE_ARN` variable not set, or set as a *secret* instead of a *variable*. |

More: [docs/04-troubleshooting.md](docs/04-troubleshooting.md)

## 11. Security best practices

- Lock `sub` to the exact repo **and** branch/environment.
- Give the role **least privilege** – only the actions the pipeline needs.
- Use **separate roles** for dev / staging / prod, with GitHub **environments** + required reviewers for prod.
- Keep `MaxSessionDuration` short (default 1 hour is fine for most pipelines).
- Watch role usage in **CloudTrail** (`AssumeRoleWithWebIdentity` events).

More: [docs/05-security-best-practices.md](docs/05-security-best-practices.md)

## 12. Cleanup

```bash
./scripts/cleanup.sh github-actions-oidc-demo-role
# Also remove the provider (only if nothing else uses it):
./scripts/cleanup.sh github-actions-oidc-demo-role --delete-provider
```

Or in the console: delete the role, then (optionally) the identity provider.

## 13. References

**GitHub**

- [About security hardening with OpenID Connect](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/about-security-hardening-with-openid-connect) – how GitHub's OIDC tokens work and every claim they contain (`sub`, `aud`, `repository`, `ref`, `environment`…)
- [Configuring OpenID Connect in Amazon Web Services](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services) – GitHub's official AWS guide
- [Controlling permissions for GITHUB_TOKEN (`permissions:` key)](https://docs.github.com/en/actions/writing-workflows/choosing-what-your-workflow-does/controlling-permissions-for-github_token)
- [Store information in variables](https://docs.github.com/en/actions/writing-workflows/choosing-what-your-workflow-does/store-information-in-variables) – repository variables (`vars.*`)
- [Managing environments for deployment](https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-deployments/managing-environments-for-deployment) – required reviewers for prod

**AWS**

- [Create an OpenID Connect (OIDC) identity provider in IAM](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html)
- [Create a role for OpenID Connect federation](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_create_for-idp_oidc.html)
- [AssumeRoleWithWebIdentity – STS API reference](https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRoleWithWebIdentity.html)
- [Available keys for OIDC federation (condition keys)](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html)
- [Security best practices in IAM](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [IAM Access Analyzer policy generation](https://docs.aws.amazon.com/IAM/latest/UserGuide/access-analyzer-policy-generation.html)

**Action used in the workflow**

- [aws-actions/configure-aws-credentials](https://github.com/aws-actions/configure-aws-credentials) – README, inputs and latest release

---

Made by **Shubham Gour** · [YouTube: Shubham Gour Tech](https://www.youtube.com/@shubhamgourtech) · [LinkedIn](https://www.linkedin.com/in/theshubhamgour)
