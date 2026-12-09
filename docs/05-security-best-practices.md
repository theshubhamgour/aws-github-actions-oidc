# 05 – Security best practices

## 1. Lock the `sub` claim tightly

| Trust `sub` | Who can assume the role | Verdict |
|---|---|---|
| `repo:OWNER/REPO:ref:refs/heads/main` | Only `main` of one repo | ✅ Good |
| `repo:OWNER/REPO:environment:prod` | Only jobs using the `prod` environment | ✅ Best for prod (add required reviewers) |
| `repo:OWNER/REPO:*` | Any branch, PR or tag in the repo | ⚠️ Anyone who can push a branch can deploy |
| `repo:OWNER/*` | Every repo of that owner | ❌ Avoid |
| `repo:*` or no `sub` condition | Any GitHub repo in the world | ❌ Never |

## 2. Least privilege

Start with only the actions the pipeline calls, scoped to specific resources (bucket, ECR repo,
ECS service). Use IAM Access Analyzer to generate a policy from CloudTrail activity once the
pipeline is working.

## 3. One role per environment

```
github-deploy-dev      ← sub: repo:OWNER/REPO:environment:dev
github-deploy-staging  ← sub: repo:OWNER/REPO:environment:staging
github-deploy-prod     ← sub: repo:OWNER/REPO:environment:prod   (+ required reviewers in GitHub)
```

Even better: put each in its own AWS account (dev / staging / prod), so a mistake in dev can't touch production.

## 4. Use GitHub environments for production

Repo → **Settings** → **Environments** → `prod` → add **required reviewers** and limit
**deployment branches** to `main`. Combined with an environment-scoped `sub`, nobody can
assume the prod role without approval.

## 5. Short sessions

The default session is 1 hour. If deployments are quick, lower it with
`role-duration-seconds` in the action (minimum 900 seconds).

## 6. Audit

Every assumption shows up in **CloudTrail** as `AssumeRoleWithWebIdentity`, including the
`role-session-name` (`gha-<run_id>` in this repo), so you can map AWS activity to a workflow run.

## 7. Remove old access keys

After migrating, delete the old pipeline IAM user's access keys and the GitHub secrets that held
them. OIDC only helps if the long-lived keys are actually gone.
