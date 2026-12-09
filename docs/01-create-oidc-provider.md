# 01 – Create the GitHub OIDC identity provider in AWS

The identity provider tells AWS: *"Tokens signed by GitHub Actions' OIDC issuer can be used
to assume roles in this account — but only roles whose trust policy allows it."*

You create it **once per AWS account**. Every repo/role in that account reuses it.

## Console

1. Open **IAM** → **Identity providers** → **Add provider**.
2. **Provider type:** OpenID Connect.
3. **Provider URL:** `https://token.actions.githubusercontent.com`
4. **Audience:** `sts.amazonaws.com`
   - This is the default audience that `aws-actions/configure-aws-credentials` requests.
5. Click **Add provider**.

You'll see the new provider with ARN:

```
arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com
```

## CLI

```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

## About the thumbprint

Older guides tell you to calculate the TLS certificate thumbprint of GitHub's OIDC endpoint.
For GitHub's provider, AWS now validates tokens using its own library of trusted root CAs,
so the thumbprint value isn't used for verification. The CLI/API may still require the
parameter, which is why the command above passes a value.

## Does adding the provider make my account less secure?

No. The provider alone grants nothing. Access only exists when a **role's trust policy**
references this provider **and** its conditions (`aud`, `sub`) match the token.
