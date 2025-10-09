# IAM User Setup Guide for DocAgent

Step-by-step guide to create a secure, least-privilege IAM user for DocAgent S3 access.

## Overview

This guide creates an IAM user with **minimal permissions**:
- ✅ List objects in a specific S3 bucket
- ✅ Read/write/delete objects in specific prefixes (`unprocessed/`, `processed/`)
- ❌ No access to other buckets
- ❌ No ability to delete or modify the bucket itself
- ❌ No access to AWS management operations

**Time Required:** 5-10 minutes

---

## Prerequisites

- AWS Account with IAM permissions
- Existing S3 bucket or ability to create one
- Access to AWS Console

---

## Step 1: Create S3 Bucket (if needed)

**If you already have a bucket, skip to Step 2.**

1. Go to S3 Console: https://s3.console.aws.amazon.com
2. Click **"Create bucket"**
3. Enter bucket name: `docagent-YOUR_NAME-$(date +%Y%m%d)`
   - Must be globally unique
   - Example: `docagent-robert-20251009`
4. Select region: `us-east-1` (or your preferred region)
5. **Block Public Access:** Keep all blocks enabled (recommended)
6. **Bucket Versioning:** Enable (optional, for safety)
7. Click **"Create bucket"**
8. **Note your bucket name** - you'll need it for the IAM policy

---

## Step 2: Prepare IAM Policy

1. Open the policy template: `config/iam/docagent-s3-policy.json`

2. Replace `YOUR_BUCKET_NAME` with your actual bucket name:

   ```bash
   # On macOS/Linux
   BUCKET_NAME="your-actual-bucket-name"
   sed "s/YOUR_BUCKET_NAME/${BUCKET_NAME}/g" \
     config/iam/docagent-s3-policy.json > /tmp/docagent-policy.json

   # Display the policy
   cat /tmp/docagent-policy.json
   ```

3. Review the policy:
   - `ListBucket`: Allows listing objects with specific prefixes
   - `GetObject`, `PutObject`, `DeleteObject`: Read/write/delete in allowed prefixes
   - `DenyOtherBuckets`: Explicitly denies access to any other S3 bucket

---

## Step 3: Create IAM Policy in AWS Console

1. Go to IAM Console: https://console.aws.amazon.com/iam/

2. Navigate to **Policies** (left sidebar)

3. Click **"Create policy"**

4. Click **"JSON"** tab

5. Paste the contents of `/tmp/docagent-policy.json` (or manually replace `YOUR_BUCKET_NAME`)

6. Click **"Next"**

7. **Policy name:** `DocAgentS3Access`

8. **Description:** `Least-privilege S3 access for DocAgent document processing`

9. Click **"Create policy"**

10. ✅ Policy created!

---

## Step 4: Create IAM User

1. In IAM Console, navigate to **Users** (left sidebar)

2. Click **"Create user"**

3. **User name:** `docagent-service`

4. **Access type:** Uncheck "Provide user access to AWS Management Console"
   - This user only needs programmatic access

5. Click **"Next"**

---

## Step 5: Attach Policy to User

1. On "Set permissions" page, select **"Attach policies directly"**

2. In the search box, type: `DocAgentS3Access`

3. Check the box next to your policy

4. Click **"Next"**

5. Review settings:
   - User name: `docagent-service`
   - Permissions: `DocAgentS3Access`

6. Click **"Create user"**

7. ✅ User created!

---

## Step 6: Create Access Keys

1. Click on the newly created user: `docagent-service`

2. Navigate to **"Security credentials"** tab

3. Scroll to **"Access keys"** section

4. Click **"Create access key"**

5. Select use case: **"Application running outside AWS"**

6. Click **"Next"**

7. **Description tag (optional):** `DocAgent local development`

8. Click **"Create access key"**

9. **⚠️ IMPORTANT:** Copy both keys immediately:
   - **Access key ID:** `AKIA...` (visible)
   - **Secret access key:** Click "Show" to reveal

10. **Store securely:**
    ```bash
    # Save to a temporary file (will configure next)
    echo "AWS_ACCESS_KEY_ID=AKIA..." > /tmp/docagent-creds.txt
    echo "AWS_SECRET_ACCESS_KEY=..." >> /tmp/docagent-creds.txt
    ```

11. ⚠️ You cannot retrieve the secret key again - store it safely!

12. Click **"Done"**

---

## Step 7: Configure AWS CLI

Now configure your local environment with the new credentials:

**Option A: Create Named Profile (Recommended)**

```bash
# Create a dedicated profile for DocAgent
aws configure --profile docagent

# Enter when prompted:
AWS Access Key ID: [paste from step 6]
AWS Secret Access Key: [paste from step 6]
Default region name: us-east-1
Default output format: json

# Test the profile
aws s3 ls s3://YOUR_BUCKET_NAME/ --profile docagent
```

**Option B: Set as Default Profile**

```bash
aws configure

# Enter the credentials from step 6
# This overwrites your default AWS configuration
```

**Option C: Environment Variables (Session-only)**

```bash
# Export for current terminal session only
export AWS_ACCESS_KEY_ID="AKIA..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_REGION="us-east-1"

# Test
aws s3 ls s3://YOUR_BUCKET_NAME/
```

---

## Step 8: Verify Permissions

Test that your IAM user has correct access:

```bash
# If using named profile, add: --profile docagent to each command

# ✅ Should work: List your bucket
aws s3 ls s3://YOUR_BUCKET_NAME/

# ✅ Should work: Upload test file
echo "test" > /tmp/test.txt
aws s3 cp /tmp/test.txt s3://YOUR_BUCKET_NAME/unprocessed/test.txt

# ✅ Should work: Download test file
aws s3 cp s3://YOUR_BUCKET_NAME/unprocessed/test.txt /tmp/test-download.txt

# ✅ Should work: Delete test file
aws s3 rm s3://YOUR_BUCKET_NAME/unprocessed/test.txt

# ❌ Should FAIL: Access other buckets
aws s3 ls s3://some-other-bucket/
# Expected: An error occurred (AccessDenied)

# ❌ Should FAIL: Delete the bucket
aws s3 rb s3://YOUR_BUCKET_NAME/
# Expected: An error occurred (AccessDenied)
```

If all tests behave as expected, your IAM setup is correct! ✅

---

## Step 9: Configure DocAgent

Update your DocAgent configuration:

```bash
# Navigate to project directory
cd /path/to/docagent

# Create .env file if it doesn't exist
cp .env.example .env 2>/dev/null || true

# Update with your bucket name
echo "DEFAULT_BUCKET=YOUR_BUCKET_NAME" >> .env
echo "AWS_REGION=us-east-1" >> .env

# If using named profile
echo "AWS_PROFILE=docagent" >> .env
```

---

## Step 10: Test DocAgent MCP Server

```bash
# Build if needed
go build -o bin/mcp-s3-server ./cmd/mcp-s3-server

# Source environment
source .env

# Test list_objects
echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_objects","arguments":{"bucket":"'$DEFAULT_BUCKET'","prefix":"unprocessed/"}}}' | ./bin/mcp-s3-server 2>/dev/null | jq

# Should return list of objects in bucket
```

---

## Security Best Practices

### 1. Credential Storage

**✅ DO:**
- Store in `~/.aws/credentials` with proper permissions (600)
- Use named profiles for multiple accounts
- Use environment variables for CI/CD
- Rotate credentials every 90 days

**❌ DON'T:**
- Commit credentials to Git
- Store in plaintext files in project directory
- Share credentials via email/Slack
- Use root account credentials

### 2. Credential Rotation

Schedule regular rotation:

```bash
# Every 90 days:
# 1. Create new access key in IAM Console
# 2. Update ~/.aws/credentials with new key
# 3. Test new credentials work
# 4. Delete old access key in IAM Console
```

### 3. Enable MFA (Optional)

For extra security, require MFA for sensitive operations:

```json
{
  "Condition": {
    "BoolIfExists": {
      "aws:MultiFactorAuthPresent": "true"
    }
  }
}
```

Add this to your IAM policy for operations like DeleteObject.

### 4. IP Restrictions (Optional)

Limit access to specific IP addresses:

```json
{
  "Condition": {
    "IpAddress": {
      "aws:SourceIp": [
        "203.0.113.0/24",
        "198.51.100.0/24"
      ]
    }
  }
}
```

### 5. CloudTrail Logging

Enable CloudTrail to audit all S3 API calls:

1. Go to CloudTrail Console
2. Create Trail
3. Log all S3 data events
4. Review logs regularly

---

## Troubleshooting

### Error: "NoCredentialProviders"

**Cause:** AWS CLI cannot find credentials

**Solution:**
```bash
# Check credential files exist
ls -la ~/.aws/

# Verify credentials are in file
cat ~/.aws/credentials

# Or set environment variables
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
```

### Error: "AccessDenied" on ListBucket

**Cause:** IAM policy not attached or incorrect bucket name

**Solution:**
1. Verify policy is attached to user in IAM Console
2. Check bucket name matches exactly (case-sensitive)
3. Verify policy has correct bucket ARN

### Error: "AccessDenied" on PutObject

**Cause:** Policy doesn't allow writes in that prefix

**Solution:**
- Ensure writing to `unprocessed/` or `processed/` prefix
- Check policy Resource section includes the prefix
- Verify S3 bucket policy isn't blocking access

---

## Policy Variants

### Read-Only Access (for testing)

Use `config/iam/docagent-s3-policy-readonly.json` for safe testing:
- ✅ List and read objects
- ❌ No write or delete permissions

### Development vs Production

**Development:** Use full read/write policy

**Production:** Consider separate users:
- `docagent-processing` - Read/write access
- `docagent-readonly` - List/read only (for monitoring)

---

## Next Steps

✅ IAM user created with least-privilege access
✅ Credentials configured locally
✅ Permissions verified
✅ DocAgent MCP server tested

**You're ready to:**
1. Upload PDF documents to `s3://YOUR_BUCKET_NAME/unprocessed/`
2. Run the DocAgent processing pipeline (Phase 2+)
3. Monitor CloudTrail logs for security audit

---

## References

- [AWS IAM Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [S3 Bucket Policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-policies.html)
- [IAM Policy Simulator](https://policysim.aws.amazon.com/) - Test policies before applying
