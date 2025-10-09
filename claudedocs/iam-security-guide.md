# IAM Security Guide for DocAgent

Comprehensive security best practices for AWS IAM in DocAgent.

## Security Principles

### 1. Least Privilege

**Principle:** Grant only the permissions needed for the specific task.

**Implementation:**
- ✅ Bucket-specific ARNs (no wildcards like `arn:aws:s3:::*`)
- ✅ Prefix-based restrictions (`unprocessed/*`, `processed/*`)
- ✅ Action-specific permissions (no `s3:*` except in deny rules)
- ❌ No `AdministratorAccess` or broad policies

**DocAgent Policy:**
```json
{
  "Resource": "arn:aws:s3:::specific-bucket-name/unprocessed/*",
  "Action": ["s3:GetObject", "s3:PutObject"]
}
```

### 2. Defense in Depth

**Multiple Security Layers:**

1. **IAM User Policy** - What the user can do
2. **S3 Bucket Policy** - What can be done to the bucket
3. **VPC Endpoints** - Network-level isolation (optional)
4. **Encryption** - Data protection at rest and in transit
5. **CloudTrail** - Audit logging
6. **AWS Config** - Compliance monitoring

### 3. Separation of Duties

**Different Users for Different Environments:**

| Environment | User | Permissions |
|-------------|------|-------------|
| Development | `docagent-dev` | Read/write test bucket |
| Staging | `docagent-staging` | Read/write staging bucket |
| Production | `docagent-prod` | Read/write production bucket |
| Monitoring | `docagent-readonly` | Read-only all buckets |

### 4. Credential Management

**Best Practices:**

✅ **DO:**
- Use named AWS profiles for each environment
- Store in `~/.aws/credentials` with mode 600
- Rotate every 90 days
- Use temporary credentials (STS) when possible
- Enable MFA for sensitive operations

❌ **DON'T:**
- Commit to Git (add `.env` to `.gitignore`)
- Store in plaintext in application code
- Share via email/Slack/messaging
- Use root account credentials
- Embed in Docker images

---

## Credential Storage Options

### Option 1: Named AWS Profile (Recommended)

**Setup:**
```bash
aws configure --profile docagent-dev
aws configure --profile docagent-prod
```

**~/.aws/credentials:**
```ini
[docagent-dev]
aws_access_key_id = AKIA...
aws_secret_access_key = ...

[docagent-prod]
aws_access_key_id = AKIA...
aws_secret_access_key = ...
```

**Usage:**
```bash
# In .env
AWS_PROFILE=docagent-dev

# Or export
export AWS_PROFILE=docagent-dev
./bin/mcp-s3-server
```

**Pros:**
- ✅ Multiple environments supported
- ✅ No credentials in project files
- ✅ Standard AWS SDK discovery
- ✅ Works with all AWS tools

**Cons:**
- ⚠️ Requires manual rotation

### Option 2: Environment Variables

**Setup:**
```bash
export AWS_ACCESS_KEY_ID=AKIA...
export AWS_SECRET_ACCESS_KEY=...
export AWS_REGION=us-east-1
```

**Pros:**
- ✅ Simple for CI/CD
- ✅ Easy to rotate
- ✅ No files to manage

**Cons:**
- ⚠️ Visible in process list
- ⚠️ Lost when shell closes
- ⚠️ Harder to manage multiple environments

### Option 3: AWS SSO (Best for Teams)

**Setup:**
```bash
aws configure sso
# Follow prompts for SSO setup
```

**Pros:**
- ✅ Centralized authentication
- ✅ Temporary credentials (automatic rotation)
- ✅ MFA enforced
- ✅ Integration with corporate identity

**Cons:**
- ⚠️ Requires AWS SSO setup
- ⚠️ More complex initial configuration

### Option 4: IAM Roles (AWS Environments)

**For EC2/ECS/Lambda:**
```bash
# Attach IAM role to instance/task
# No credentials needed in code
```

**Pros:**
- ✅ No credential management
- ✅ Automatic rotation
- ✅ Audit trail
- ✅ Most secure option

**Cons:**
- ⚠️ Only works on AWS infrastructure

---

## IAM Policy Hardening

### 1. Explicit Deny for Other Buckets

Prevent accidental access to other S3 buckets:

```json
{
  "Sid": "DenyOtherBuckets",
  "Effect": "Deny",
  "Action": "s3:*",
  "NotResource": [
    "arn:aws:s3:::allowed-bucket",
    "arn:aws:s3:::allowed-bucket/*"
  ]
}
```

### 2. Require Encryption

Force encryption for uploaded objects:

```json
{
  "Sid": "RequireEncryption",
  "Effect": "Deny",
  "Action": "s3:PutObject",
  "Resource": "arn:aws:s3:::bucket-name/*",
  "Condition": {
    "StringNotEquals": {
      "s3:x-amz-server-side-encryption": "AES256"
    }
  }
}
```

### 3. MFA for Delete Operations

Require MFA token for deleting objects:

```json
{
  "Sid": "RequireMFAForDelete",
  "Effect": "Deny",
  "Action": "s3:DeleteObject",
  "Resource": "arn:aws:s3:::bucket-name/*",
  "Condition": {
    "BoolIfExists": {
      "aws:MultiFactorAuthPresent": "false"
    }
  }
}
```

### 4. IP Address Restrictions

Limit access to specific IP ranges:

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

### 5. Time-Based Access

Allow access only during business hours:

```json
{
  "Condition": {
    "DateGreaterThan": {"aws:CurrentTime": "2024-01-01T09:00:00Z"},
    "DateLessThan": {"aws:CurrentTime": "2024-12-31T17:00:00Z"}
  }
}
```

---

## Credential Rotation

### Rotation Schedule

**Every 90 Days:**
1. Create new access key
2. Update application configuration
3. Test new credentials
4. Delete old access key

**Automation Script:**

```bash
#!/bin/bash
# rotate-credentials.sh

USER_NAME="docagent-service"

# 1. Create new key
NEW_KEY=$(aws iam create-access-key --user-name "$USER_NAME" --output json)
NEW_ACCESS_KEY_ID=$(echo "$NEW_KEY" | jq -r '.AccessKey.AccessKeyId')
NEW_SECRET_KEY=$(echo "$NEW_KEY" | jq -r '.AccessKey.SecretAccessKey')

echo "New credentials created:"
echo "Access Key: $NEW_ACCESS_KEY_ID"
echo "Secret Key: $NEW_SECRET_KEY"

# 2. Update local configuration
aws configure set aws_access_key_id "$NEW_ACCESS_KEY_ID" --profile docagent
aws configure set aws_secret_access_key "$NEW_SECRET_KEY" --profile docagent

# 3. Test new credentials
if aws s3 ls --profile docagent &> /dev/null; then
    echo "✓ New credentials work!"

    # 4. List old keys
    echo ""
    echo "Old access keys (delete after verifying):"
    aws iam list-access-keys --user-name "$USER_NAME" --query 'AccessKeyMetadata[?AccessKeyId!=`'$NEW_ACCESS_KEY_ID'`].[AccessKeyId,CreateDate]' --output table

    echo ""
    read -p "Delete old keys? (y/N): " confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        # Delete old keys
        OLD_KEYS=$(aws iam list-access-keys --user-name "$USER_NAME" --query 'AccessKeyMetadata[?AccessKeyId!=`'$NEW_ACCESS_KEY_ID'`].AccessKeyId' --output text)
        for OLD_KEY_ID in $OLD_KEYS; do
            aws iam delete-access-key --user-name "$USER_NAME" --access-key-id "$OLD_KEY_ID"
            echo "✓ Deleted: $OLD_KEY_ID"
        done
    fi
else
    echo "❌ New credentials don't work!"
    echo "Keeping old credentials active."
fi
```

---

## Monitoring and Auditing

### 1. CloudTrail Logging

**Enable CloudTrail for S3 data events:**

```bash
# Create trail
aws cloudtrail create-trail \
  --name docagent-s3-audit \
  --s3-bucket-name my-cloudtrail-logs

# Enable logging for S3 data events
aws cloudtrail put-event-selectors \
  --trail-name docagent-s3-audit \
  --event-selectors '[{
    "ReadWriteType": "All",
    "IncludeManagementEvents": true,
    "DataResources": [{
      "Type": "AWS::S3::Object",
      "Values": ["arn:aws:s3:::docagent-bucket/*"]
    }]
  }]'

# Start logging
aws cloudtrail start-logging --name docagent-s3-audit
```

**Query Logs:**
```bash
# Find all S3 operations
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceType,AttributeValue=AWS::S3::Object \
  --max-results 50
```

### 2. Access Analyzer

**Detect unintended access:**

```bash
# Create analyzer
aws accessanalyzer create-analyzer \
  --analyzer-name docagent-analyzer \
  --type ACCOUNT

# List findings
aws accessanalyzer list-findings \
  --analyzer-arn arn:aws:access-analyzer:us-east-1:123456789:analyzer/docagent-analyzer
```

### 3. CloudWatch Alarms

**Alert on suspicious activity:**

```bash
# Create alarm for failed S3 access attempts
aws cloudwatch put-metric-alarm \
  --alarm-name docagent-s3-access-denied \
  --alarm-description "Alert on S3 AccessDenied errors" \
  --metric-name AccessDenied \
  --namespace AWS/S3 \
  --statistic Sum \
  --period 300 \
  --threshold 10 \
  --comparison-operator GreaterThanThreshold
```

### 4. AWS Config Rules

**Ensure compliance:**

```bash
# Check S3 buckets have encryption enabled
aws configservice put-config-rule \
  --config-rule '{
    "ConfigRuleName": "s3-bucket-encryption-enabled",
    "Source": {
      "Owner": "AWS",
      "SourceIdentifier": "S3_BUCKET_SERVER_SIDE_ENCRYPTION_ENABLED"
    }
  }'
```

---

## Incident Response

### Compromised Credentials

**Immediate Actions:**

1. **Disable the access key:**
   ```bash
   aws iam update-access-key \
     --user-name docagent-service \
     --access-key-id AKIA... \
     --status Inactive
   ```

2. **Review CloudTrail logs:**
   ```bash
   aws cloudtrail lookup-events \
     --lookup-attributes AttributeKey=AccessKeyId,AttributeValue=AKIA... \
     --start-time 2024-01-01T00:00:00Z
   ```

3. **Assess impact:**
   - What resources were accessed?
   - Were any objects modified or deleted?
   - Were objects exfiltrated?

4. **Rotate all credentials:**
   ```bash
   ./scripts/rotate-credentials.sh
   ```

5. **Notify security team**

6. **Document incident**

### Detection Indicators

**Signs of compromise:**
- ⚠️ Access from unusual IP addresses
- ⚠️ Access at unusual times
- ⚠️ High volume of API calls
- ⚠️ AccessDenied errors (unauthorized access attempts)
- ⚠️ Unexpected object deletions
- ⚠️ Large data transfers

---

## Compliance Checklist

### Pre-Production

- [ ] IAM user created with least-privilege policy
- [ ] MFA enabled on IAM user account
- [ ] Access keys rotated (< 90 days old)
- [ ] CloudTrail logging enabled
- [ ] S3 bucket encryption enabled
- [ ] S3 bucket versioning enabled
- [ ] S3 bucket logging enabled
- [ ] CloudWatch alarms configured
- [ ] No credentials in code repository
- [ ] `.env` in `.gitignore`
- [ ] Named AWS profile configured
- [ ] Tested credential rotation procedure

### Production

- [ ] Separate IAM users for dev/staging/prod
- [ ] AWS SSO or IAM roles (if applicable)
- [ ] Bucket policies restrict public access
- [ ] VPC endpoints for S3 (optional)
- [ ] Regular access reviews (quarterly)
- [ ] Incident response plan documented
- [ ] Security contact configured
- [ ] AWS Config rules enabled
- [ ] Cost alerts configured
- [ ] Backup and recovery tested

---

## Cost Optimization

### S3 Cost Breakdown

**For DocAgent typical usage (1000 documents/month):**

| Service | Usage | Cost/Month |
|---------|-------|------------|
| S3 Storage | 10 GB | $0.23 |
| PUT Requests | 1,000 | $0.01 |
| GET Requests | 10,000 | $0.01 |
| Data Transfer | 1 GB out | $0.09 |
| CloudTrail | S3 data events | $0.10 |
| **Total** | | **~$0.44/month** |

### Cost Optimization Tips

1. **Lifecycle Policies:**
   ```bash
   # Move processed documents to cheaper storage after 30 days
   aws s3api put-bucket-lifecycle-configuration \
     --bucket docagent-bucket \
     --lifecycle-configuration file://lifecycle.json
   ```

2. **Intelligent-Tiering:**
   - Automatically moves infrequently accessed objects to cheaper storage
   - ~$0.0025/object/month monitoring fee

3. **Requester Pays:**
   - Not recommended for DocAgent (you control access)

4. **Cost Alerts:**
   ```bash
   aws budgets create-budget \
     --account-id 123456789012 \
     --budget file://budget.json \
     --notifications-with-subscribers file://notifications.json
   ```

---

## References

- [AWS IAM Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [S3 Security Best Practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security-best-practices.html)
- [AWS Security Hub](https://aws.amazon.com/security-hub/)
- [CIS AWS Foundations Benchmark](https://www.cisecurity.org/benchmark/amazon_web_services)
- [IAM Policy Simulator](https://policysim.aws.amazon.com/)
