#!/bin/bash
# Interactive S3 setup script for DocAgent

set -e

echo "╔════════════════════════════════════════════════════════════╗"
echo "║         DocAgent S3 Setup - Interactive Guide              ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo "❌ AWS CLI not found. Please install it first:"
    echo "   brew install awscli"
    exit 1
fi

echo "✓ AWS CLI found"
echo ""

# Check current credentials
echo "Checking current AWS credentials..."
if aws sts get-caller-identity &> /dev/null; then
    echo "✓ AWS credentials already configured!"
    aws sts get-caller-identity --output table
    echo ""
    read -p "Do you want to reconfigure? (y/N): " reconfigure
    if [[ ! "$reconfigure" =~ ^[Yy]$ ]]; then
        echo "Keeping existing credentials."
    else
        echo ""
        echo "Run: aws configure"
        echo "Then re-run this script."
        exit 0
    fi
else
    echo "❌ No valid AWS credentials found"
    echo ""
    echo "═══════════════════════════════════════════════════════════"
    echo "  How to get AWS credentials:"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo "1. Log into AWS Console: https://console.aws.amazon.com"
    echo "2. Navigate to: IAM → Users → [Your User] → Security Credentials"
    echo "3. Click: 'Create Access Key'"
    echo "4. Select: 'Application running outside AWS'"
    echo "5. Copy the Access Key ID and Secret Access Key"
    echo ""
    echo "Then run: aws configure"
    echo "And enter your credentials when prompted."
    echo ""
    exit 1
fi

# List available buckets
echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  Available S3 Buckets:"
echo "═══════════════════════════════════════════════════════════"
echo ""

buckets=$(aws s3 ls 2>&1)
if [ $? -eq 0 ] && [ ! -z "$buckets" ]; then
    echo "$buckets" | awk '{print "  • " $3}'
    echo ""
    echo "✓ Found existing buckets"
    echo ""
    read -p "Enter bucket name to use (or press Enter to create new): " bucket_name
else
    echo "  (No buckets found)"
    echo ""
    bucket_name=""
fi

# Create new bucket if needed
if [ -z "$bucket_name" ]; then
    echo ""
    echo "═══════════════════════════════════════════════════════════"
    echo "  Create New Bucket:"
    echo "═══════════════════════════════════════════════════════════"
    echo ""

    default_bucket="docagent-test-$(date +%s)"
    read -p "Enter bucket name [$default_bucket]: " bucket_name
    bucket_name=${bucket_name:-$default_bucket}

    echo ""
    echo "Creating bucket: $bucket_name"

    if aws s3 mb "s3://${bucket_name}" 2>&1; then
        echo "✓ Bucket created successfully"
    else
        echo "❌ Failed to create bucket"
        exit 1
    fi
fi

# Verify bucket access
echo ""
echo "Verifying bucket access..."
if aws s3 ls "s3://${bucket_name}/" &> /dev/null; then
    echo "✓ Bucket access verified"
else
    echo "❌ Cannot access bucket: $bucket_name"
    exit 1
fi

# Create test structure
echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  Setting up test directory structure:"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Check if unprocessed/ prefix exists
if aws s3 ls "s3://${bucket_name}/unprocessed/" &> /dev/null; then
    file_count=$(aws s3 ls "s3://${bucket_name}/unprocessed/" | wc -l)
    echo "✓ unprocessed/ prefix exists ($file_count files)"
else
    echo "Creating unprocessed/ prefix..."

    # Create local test file
    mkdir -p test-upload
    cat > test-upload/sample.txt << 'EOF'
DocAgent Test Document
======================

This is a sample document for testing the DocAgent MCP server.

Document Type: Test
Created: $(date)
Purpose: Verify S3 integration
EOF

    # Upload test file
    if aws s3 cp test-upload/sample.txt "s3://${bucket_name}/unprocessed/sample.txt"; then
        echo "✓ Uploaded test file"
        rm -rf test-upload
    else
        echo "❌ Failed to upload test file"
        exit 1
    fi
fi

# Save configuration
echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  Saving Configuration:"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Create or update .env file
if [ -f .env ]; then
    # Update existing .env
    if grep -q "^DEFAULT_BUCKET=" .env; then
        sed -i.bak "s|^DEFAULT_BUCKET=.*|DEFAULT_BUCKET=${bucket_name}|" .env
        rm -f .env.bak
    else
        echo "DEFAULT_BUCKET=${bucket_name}" >> .env
    fi
else
    # Create new .env from example
    if [ -f .env.example ]; then
        cp .env.example .env
        sed -i.bak "s|DEFAULT_BUCKET=.*|DEFAULT_BUCKET=${bucket_name}|" .env
        rm -f .env.bak
    else
        echo "DEFAULT_BUCKET=${bucket_name}" > .env
    fi
fi

echo "✓ Configuration saved to .env"
echo ""

# Export for current session
export DEFAULT_BUCKET="${bucket_name}"

# Test MCP server
echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  Testing MCP Server:"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Build if needed
if [ ! -f "bin/mcp-s3-server" ]; then
    echo "Building MCP server..."
    go build -o bin/mcp-s3-server ./cmd/mcp-s3-server
    echo "✓ Build complete"
fi

echo ""
echo "Test 1: Listing objects in ${bucket_name}/unprocessed/"
echo ""

result=$(echo "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"list_objects\",\"arguments\":{\"bucket\":\"${bucket_name}\",\"prefix\":\"unprocessed/\",\"max_results\":5}}}" | ./bin/mcp-s3-server 2>/dev/null)

if echo "$result" | jq -e '.result.content[0].text' > /dev/null 2>&1; then
    echo "✓ list_objects successful"
    echo ""
    echo "Found objects:"
    echo "$result" | jq -r '.result.content[0].text' | jq -r '.objects[] | "  • \(.key) (\(.size) bytes)"'
else
    echo "❌ list_objects failed"
    echo "$result" | jq
    exit 1
fi

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    Setup Complete! ✓                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "Configuration:"
echo "  • Bucket: ${bucket_name}"
echo "  • Region: $(aws configure get region)"
echo "  • Test files: Ready"
echo ""
echo "Next steps:"
echo "  1. Run tests: ./scripts/test-mcp.sh"
echo "  2. Upload PDFs: aws s3 cp your-file.pdf s3://${bucket_name}/unprocessed/"
echo "  3. Start Phase 2: Build the agent framework"
echo ""
echo "Environment variable (for this session):"
echo "  export DEFAULT_BUCKET=${bucket_name}"
echo ""
