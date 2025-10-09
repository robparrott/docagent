# IAM Configuration for DocAgent

Quick reference for IAM setup.

## 📁 Files in This Directory

- **`docagent-s3-policy.json`** - Full read/write IAM policy
- **`docagent-s3-policy-readonly.json`** - Read-only policy for testing
- **`setup-guide.md`** - Detailed step-by-step AWS Console instructions

## 🚀 Quick Start

### Option 1: Automated Setup (Recommended)

```bash
# Run from project root
./scripts/setup-iam.sh
```

This script:
- ✅ Creates IAM policy
- ✅ Creates IAM user (`docagent-service`)
- ✅ Generates access keys
- ✅ Configures local AWS profile
- ✅ Tests permissions
- ⏱️ Takes ~2 minutes

### Option 2: Manual Setup

Follow the detailed guide: [`setup-guide.md`](./setup-guide.md)

⏱️ Takes ~10 minutes

## 🔐 What Gets Created

### IAM Policy: `DocAgentS3Access`

**Allows:**
- ✅ List specific bucket contents
- ✅ Read objects from `unprocessed/` and `processed/`
- ✅ Write objects to `unprocessed/` and `processed/`
- ✅ Delete objects (for cleanup)
- ✅ Get/update object metadata

**Denies:**
- ❌ Access to other S3 buckets
- ❌ Bucket deletion or modification
- ❌ Bucket policy changes

### IAM User: `docagent-service`

- **Purpose:** Programmatic S3 access for DocAgent
- **Access:** API/SDK only (no console access)
- **Policies:** DocAgentS3Access only

### AWS Profile: `docagent`

- **Location:** `~/.aws/credentials`
- **Contains:** Access key ID and secret key
- **Usage:** `aws s3 ls --profile docagent`

## 📝 Policy Customization

### Replace Bucket Name

```bash
BUCKET_NAME="your-bucket-name"

sed "s/YOUR_BUCKET_NAME/${BUCKET_NAME}/g" \
  docagent-s3-policy.json > /tmp/custom-policy.json
```

### Add MFA Requirement

Add to any statement:

```json
{
  "Condition": {
    "BoolIfExists": {
      "aws:MultiFactorAuthPresent": "true"
    }
  }
}
```

### Restrict to Specific IPs

Add to any statement:

```json
{
  "Condition": {
    "IpAddress": {
      "aws:SourceIp": ["203.0.113.0/24"]
    }
  }
}
```

### Make Read-Only

Use `docagent-s3-policy-readonly.json` instead:
- ✅ List and read objects
- ❌ No write or delete permissions

## ✅ Verification

Test your IAM setup:

```bash
# Using AWS profile
aws s3 ls s3://YOUR_BUCKET_NAME/ --profile docagent

# Using environment variables
export AWS_ACCESS_KEY_ID=AKIA...
export AWS_SECRET_ACCESS_KEY=...
aws s3 ls s3://YOUR_BUCKET_NAME/

# Test with DocAgent MCP server
source .env
./bin/mcp-s3-server
```

## 🔄 Credential Rotation

**Every 90 days:**

```bash
# 1. Create new key
aws iam create-access-key --user-name docagent-service

# 2. Update ~/.aws/credentials
aws configure --profile docagent
# Enter new credentials

# 3. Test
aws s3 ls --profile docagent

# 4. Delete old key
aws iam delete-access-key \
  --user-name docagent-service \
  --access-key-id OLD_KEY_ID
```

## 🛡️ Security Best Practices

1. **Never commit credentials to Git**
   - `.env` is in `.gitignore`
   - `~/.aws/credentials` is outside project

2. **Use named profiles**
   - Easier to manage multiple environments
   - Clearer in application config

3. **Rotate regularly**
   - Set calendar reminder for 90 days
   - Test new credentials before deleting old

4. **Monitor usage**
   - Enable CloudTrail logging
   - Set up CloudWatch alarms
   - Review access patterns monthly

5. **Least privilege**
   - Only grant permissions needed
   - Use read-only policy for testing
   - Separate users for dev/prod

## 📚 Additional Resources

- **Security Guide:** [`../../claudedocs/iam-security-guide.md`](../../claudedocs/iam-security-guide.md)
- **Setup Guide:** [`./setup-guide.md`](./setup-guide.md)
- **S3 Setup:** [`../../claudedocs/s3-setup-guide.md`](../../claudedocs/s3-setup-guide.md)

## 🆘 Troubleshooting

### "AccessDenied" errors

1. Verify policy is attached:
   ```bash
   aws iam list-attached-user-policies --user-name docagent-service
   ```

2. Check bucket name matches:
   ```bash
   grep YOUR_BUCKET_NAME docagent-s3-policy.json
   ```

3. Wait for IAM propagation (up to 60 seconds)

### "NoCredentialProviders"

1. Check credentials file exists:
   ```bash
   cat ~/.aws/credentials
   ```

2. Verify profile name:
   ```bash
   aws configure list-profiles
   ```

3. Set environment variable:
   ```bash
   export AWS_PROFILE=docagent
   ```

### "InvalidAccessKeyId"

1. Verify key is active:
   ```bash
   aws iam list-access-keys --user-name docagent-service
   ```

2. Check for typos in credentials file

3. Rotate credentials (may be expired)

## 💰 Cost

**Typical usage:**
- IAM user: **Free**
- IAM policy: **Free**
- CloudTrail logs: **~$0.10/month**
- S3 API calls: **~$0.01/month**

**Total: < $0.15/month**

---

**Questions?** See [`setup-guide.md`](./setup-guide.md) for detailed instructions.
