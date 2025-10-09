# S3 Setup Guide for DocAgent

Step-by-step guide to configure AWS S3 for testing the MCP server.

## Option 1: Using Existing AWS Credentials (Recommended)

If you already have AWS credentials configured, skip to **Testing** section.

Check if you have credentials:
```bash
# Check for AWS CLI configuration
ls -la ~/.aws/

# If you have AWS CLI, check configuration
aws configure list
```

## Option 2: Configure New AWS Credentials

### Step 1: Get AWS Credentials

You need:
- AWS Access Key ID
- AWS Secret Access Key
- AWS Region (e.g., us-east-1)

**Where to get them:**
1. Log into AWS Console: https://console.aws.amazon.com
2. Go to IAM → Users → Your User → Security Credentials
3. Create Access Key → Select "Application running outside AWS"
4. Save the Access Key ID and Secret Access Key

### Step 2: Configure Credentials

**Method A: Using AWS CLI (if installed)**
```bash
aws configure
# Enter Access Key ID
# Enter Secret Access Key
# Enter Region (e.g., us-east-1)
# Enter output format (json)
```

**Method B: Manual Configuration**
```bash
# Create AWS config directory
mkdir -p ~/.aws

# Create credentials file
cat > ~/.aws/credentials << 'EOF'
[default]
aws_access_key_id = YOUR_ACCESS_KEY_HERE
aws_secret_access_key = YOUR_SECRET_KEY_HERE
EOF

# Create config file
cat > ~/.aws/config << 'EOF'
[default]
region = us-east-1
output = json
EOF

# Secure the files
chmod 600 ~/.aws/credentials
chmod 600 ~/.aws/config
```

**Method C: Environment Variables (Temporary)**
```bash
export AWS_ACCESS_KEY_ID=your_access_key
export AWS_SECRET_ACCESS_KEY=your_secret_key
export AWS_REGION=us-east-1
```

## Step 3: Create or Use S3 Bucket

### Option A: Use Existing Bucket

If you have an existing S3 bucket, note its name.

### Option B: Create New Bucket

**Using AWS CLI:**
```bash
# Choose a unique bucket name (must be globally unique)
export BUCKET_NAME="docagent-test-$(date +%s)"

# Create bucket
aws s3 mb s3://${BUCKET_NAME}

# Verify
aws s3 ls s3://${BUCKET_NAME}/
```

**Using AWS Console:**
1. Go to S3 console: https://s3.console.aws.amazon.com
2. Click "Create bucket"
3. Enter unique name (e.g., `docagent-test-yourname`)
4. Select region
5. Keep default settings
6. Click "Create bucket"

## Step 4: Upload Test Documents

### Create Test Directory Structure

```bash
# Set your bucket name
export BUCKET_NAME=your-bucket-name

# Create local test files
mkdir -p test-documents/unprocessed
mkdir -p test-documents/processed

# Create a simple test PDF (requires common tools)
# Option 1: If you have existing PDFs, copy them
cp ~/Documents/*.pdf test-documents/unprocessed/

# Option 2: Create a simple text file for testing
echo "Test document for DocAgent" > test-documents/unprocessed/test.txt
```

### Upload to S3

```bash
# Upload test files
aws s3 sync test-documents/unprocessed/ s3://${BUCKET_NAME}/unprocessed/

# Verify upload
aws s3 ls s3://${BUCKET_NAME}/unprocessed/
```

## Step 5: Test MCP Server

### Basic Connection Test

```bash
# Export bucket name for tests
export DEFAULT_BUCKET=${BUCKET_NAME}

# Test list_objects (should show your uploaded files)
echo "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"list_objects\",\"arguments\":{\"bucket\":\"${DEFAULT_BUCKET}\",\"prefix\":\"unprocessed/\"}}}" | ./bin/mcp-s3-server 2>/dev/null | jq
```

Expected output:
```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "content": [
      {
        "type": "text",
        "text": "{\n  \"objects\": [\n    {\n      \"key\": \"unprocessed/test.txt\",\n      \"size\": 28,\n      ...\n    }\n  ],\n  \"is_truncated\": false,\n  \"object_count\": 1\n}"
      }
    ]
  }
}
```

### Test Get Object

```bash
# Get the first file from your list (adjust key name)
echo "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"get_object\",\"arguments\":{\"bucket\":\"${DEFAULT_BUCKET}\",\"key\":\"unprocessed/test.txt\"}}}" | ./bin/mcp-s3-server 2>/dev/null | jq
```

## Automated Test Script

Use the provided test script:

```bash
# Make sure DEFAULT_BUCKET is set
export DEFAULT_BUCKET=your-bucket-name

# Run the test
./scripts/test-mcp.sh
```

## Troubleshooting

### Error: "NoCredentialProviders"

**Problem:** AWS credentials not configured

**Solution:**
```bash
# Check credential files exist
ls -la ~/.aws/

# Or set environment variables
export AWS_ACCESS_KEY_ID=your_key
export AWS_SECRET_ACCESS_KEY=your_secret
export AWS_REGION=us-east-1
```

### Error: "NoSuchBucket"

**Problem:** Bucket doesn't exist or wrong name

**Solution:**
```bash
# List your buckets
aws s3 ls

# Verify bucket name is correct
echo $DEFAULT_BUCKET
```

### Error: "AccessDenied"

**Problem:** IAM permissions insufficient

**Solution:** Your IAM user needs these permissions:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:ListBucket",
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject"
      ],
      "Resource": [
        "arn:aws:s3:::your-bucket-name",
        "arn:aws:s3:::your-bucket-name/*"
      ]
    }
  ]
}
```

### Server Logs

Check stderr for detailed logs:
```bash
echo '...' | ./bin/mcp-s3-server 2>&1 | tee /tmp/mcp-debug.log
```

## Security Best Practices

1. **Never commit credentials:** Ensure `.env` and `~/.aws/` are in `.gitignore`
2. **Use IAM roles when possible:** For EC2/ECS deployments
3. **Least privilege:** Only grant necessary S3 permissions
4. **Rotate credentials regularly:** Change access keys periodically
5. **Use AWS CloudTrail:** Monitor S3 access logs

## Next Steps

Once S3 is working:
1. ✅ Verify list_objects returns your files
2. ✅ Verify get_object retrieves content
3. 🎯 Ready to start Phase 2: Agent Framework

## Cost Considerations

- **S3 Storage:** First 50 TB = $0.023 per GB/month
- **Data Transfer:** First 100 GB/month free (outbound)
- **Requests:** $0.0004 per 1,000 PUT/POST, $0.0004 per 10,000 GET
- **Estimated cost for testing:** < $0.10/month

## Cleanup

When done testing:
```bash
# Delete test files
aws s3 rm s3://${BUCKET_NAME}/unprocessed/ --recursive

# Delete bucket (if created for testing)
aws s3 rb s3://${BUCKET_NAME}

# Remove local test files
rm -rf test-documents/
```
