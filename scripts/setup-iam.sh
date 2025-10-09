#!/bin/bash
# Automated IAM user setup for DocAgent
# Requires: AWS CLI configured with admin permissions

set -e

echo "╔════════════════════════════════════════════════════════════╗"
echo "║         DocAgent IAM Setup - Automated Script             ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Check AWS CLI
if ! command -v aws &> /dev/null; then
    echo "❌ AWS CLI not found. Please install: brew install awscli"
    exit 1
fi

# Check for admin credentials
if ! aws sts get-caller-identity &> /dev/null; then
    echo "❌ No valid AWS credentials found"
    echo "   Run: aws configure"
    exit 1
fi

echo "✓ AWS CLI configured"
echo ""

# Get bucket name
read -p "Enter S3 bucket name: " BUCKET_NAME

if [ -z "$BUCKET_NAME" ]; then
    echo "❌ Bucket name required"
    exit 1
fi

# Verify bucket exists
if ! aws s3 ls "s3://${BUCKET_NAME}" &> /dev/null; then
    echo "❌ Bucket not found: ${BUCKET_NAME}"
    read -p "Create bucket? (y/N): " create_bucket
    if [[ "$create_bucket" =~ ^[Yy]$ ]]; then
        aws s3 mb "s3://${BUCKET_NAME}"
        echo "✓ Bucket created"
    else
        exit 1
    fi
fi

echo "✓ Bucket exists: ${BUCKET_NAME}"
echo ""

# Prepare policy document
POLICY_FILE="/tmp/docagent-policy-${BUCKET_NAME}.json"
sed "s/YOUR_BUCKET_NAME/${BUCKET_NAME}/g" config/iam/docagent-s3-policy.json > "$POLICY_FILE"

echo "═══════════════════════════════════════════════════════════"
echo "  Creating IAM Policy"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Create IAM policy
POLICY_NAME="DocAgentS3Access-${BUCKET_NAME}"
POLICY_ARN=$(aws iam create-policy \
    --policy-name "$POLICY_NAME" \
    --policy-document "file://${POLICY_FILE}" \
    --description "Least-privilege S3 access for DocAgent on bucket ${BUCKET_NAME}" \
    --query 'Policy.Arn' \
    --output text 2>/dev/null || \
    aws iam list-policies --scope Local --query "Policies[?PolicyName=='${POLICY_NAME}'].Arn" --output text)

if [ -z "$POLICY_ARN" ]; then
    echo "❌ Failed to create or find policy"
    exit 1
fi

echo "✓ Policy: ${POLICY_ARN}"
echo ""

# Create IAM user
echo "═══════════════════════════════════════════════════════════"
echo "  Creating IAM User"
echo "═══════════════════════════════════════════════════════════"
echo ""

USER_NAME="docagent-service"

if aws iam get-user --user-name "$USER_NAME" &> /dev/null; then
    echo "⚠️  User already exists: ${USER_NAME}"
    read -p "Continue with existing user? (y/N): " continue_existing
    if [[ ! "$continue_existing" =~ ^[Yy]$ ]]; then
        exit 1
    fi
else
    aws iam create-user \
        --user-name "$USER_NAME" \
        --tags Key=Project,Value=DocAgent Key=Purpose,Value=S3Access &> /dev/null
    echo "✓ User created: ${USER_NAME}"
fi

echo ""

# Attach policy to user
echo "Attaching policy to user..."
aws iam attach-user-policy \
    --user-name "$USER_NAME" \
    --policy-arn "$POLICY_ARN" 2>/dev/null || echo "⚠️  Policy may already be attached"

echo "✓ Policy attached"
echo ""

# Create access key
echo "═══════════════════════════════════════════════════════════"
echo "  Creating Access Key"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Check if user already has access keys
KEY_COUNT=$(aws iam list-access-keys --user-name "$USER_NAME" --query 'AccessKeyMetadata | length(@)' --output text)

if [ "$KEY_COUNT" -ge 2 ]; then
    echo "⚠️  User already has maximum (2) access keys"
    echo "   Delete an existing key first:"
    echo "   aws iam list-access-keys --user-name ${USER_NAME}"
    echo "   aws iam delete-access-key --user-name ${USER_NAME} --access-key-id <KEY_ID>"
    exit 1
fi

ACCESS_KEY_OUTPUT=$(aws iam create-access-key --user-name "$USER_NAME" --output json)
ACCESS_KEY_ID=$(echo "$ACCESS_KEY_OUTPUT" | jq -r '.AccessKey.AccessKeyId')
SECRET_ACCESS_KEY=$(echo "$ACCESS_KEY_OUTPUT" | jq -r '.AccessKey.SecretAccessKey')

echo "✓ Access key created"
echo ""

# Display credentials
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                 SAVE THESE CREDENTIALS                     ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "AWS_ACCESS_KEY_ID=${ACCESS_KEY_ID}"
echo "AWS_SECRET_ACCESS_KEY=${SECRET_ACCESS_KEY}"
echo ""
echo "⚠️  WARNING: Save these now! Secret cannot be retrieved again."
echo ""

# Configure local environment
read -p "Configure local environment now? (Y/n): " configure_local
if [[ ! "$configure_local" =~ ^[Nn]$ ]]; then
    echo ""
    echo "═══════════════════════════════════════════════════════════"
    echo "  Configuring Local Environment"
    echo "═══════════════════════════════════════════════════════════"
    echo ""

    # Create named profile
    aws configure set aws_access_key_id "$ACCESS_KEY_ID" --profile docagent
    aws configure set aws_secret_access_key "$SECRET_ACCESS_KEY" --profile docagent
    aws configure set region "$(aws configure get region)" --profile docagent
    aws configure set output json --profile docagent

    echo "✓ AWS profile 'docagent' created"

    # Update .env
    if [ -f .env ]; then
        # Backup existing
        cp .env .env.backup
        echo "✓ Backed up existing .env"
    fi

    cat > .env << EOF
# DocAgent Configuration
DEFAULT_BUCKET=${BUCKET_NAME}
AWS_PROFILE=docagent
AWS_REGION=$(aws configure get region)

# Or use credentials directly (less secure):
# AWS_ACCESS_KEY_ID=${ACCESS_KEY_ID}
# AWS_SECRET_ACCESS_KEY=${SECRET_ACCESS_KEY}
EOF

    echo "✓ Updated .env file"
    echo ""
fi

# Test permissions
echo "═══════════════════════════════════════════════════════════"
echo "  Testing Permissions"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Give AWS a moment to propagate
sleep 2

# Test with new credentials
export AWS_ACCESS_KEY_ID="$ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$SECRET_ACCESS_KEY"

echo "Test 1: List bucket contents"
if aws s3 ls "s3://${BUCKET_NAME}/" --no-sign-request 2>&1 | grep -q "AccessDenied\|InvalidAccessKeyId"; then
    sleep 3  # IAM propagation delay
fi

if aws s3 ls "s3://${BUCKET_NAME}/" &> /dev/null; then
    echo "  ✓ Can list bucket"
else
    echo "  ⚠️  Cannot list bucket (may need time for IAM propagation)"
fi

echo ""
echo "Test 2: Upload test file"
echo "test" > /tmp/docagent-test.txt
if aws s3 cp /tmp/docagent-test.txt "s3://${BUCKET_NAME}/unprocessed/test.txt" &> /dev/null; then
    echo "  ✓ Can upload objects"

    echo ""
    echo "Test 3: Download test file"
    if aws s3 cp "s3://${BUCKET_NAME}/unprocessed/test.txt" /tmp/docagent-test-download.txt &> /dev/null; then
        echo "  ✓ Can download objects"
    fi

    echo ""
    echo "Test 4: Delete test file"
    if aws s3 rm "s3://${BUCKET_NAME}/unprocessed/test.txt" &> /dev/null; then
        echo "  ✓ Can delete objects"
    fi
else
    echo "  ⚠️  Cannot upload (may need time for IAM propagation)"
fi

rm -f /tmp/docagent-test.txt /tmp/docagent-test-download.txt

echo ""
echo "Test 5: Access denied on other buckets"
OTHER_BUCKET="some-random-bucket-that-does-not-exist-12345"
if aws s3 ls "s3://${OTHER_BUCKET}/" 2>&1 | grep -q "AccessDenied"; then
    echo "  ✓ Correctly denied access to other buckets"
else
    echo "  ℹ️  Other bucket test inconclusive"
fi

# Summary
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    Setup Complete! ✓                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "Summary:"
echo "  • IAM User: ${USER_NAME}"
echo "  • IAM Policy: ${POLICY_NAME}"
echo "  • S3 Bucket: ${BUCKET_NAME}"
echo "  • AWS Profile: docagent"
echo ""
echo "Usage:"
echo "  # Use with AWS CLI"
echo "  aws s3 ls s3://${BUCKET_NAME}/ --profile docagent"
echo ""
echo "  # Use with DocAgent"
echo "  source .env"
echo "  ./bin/mcp-s3-server"
echo ""
echo "Security Notes:"
echo "  • Credentials saved to ~/.aws/credentials (profile: docagent)"
echo "  • Rotate access keys every 90 days"
echo "  • Monitor usage in CloudTrail"
echo "  • Never commit .env to git"
echo ""

# Cleanup
rm -f "$POLICY_FILE"
