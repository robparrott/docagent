#!/bin/bash
# Basic test of MCP server - checks that it starts and responds to tool list requests

set -e

echo "=== MCP S3 Server Basic Test ==="
echo ""

# Build server if needed
if [ ! -f "bin/mcp-s3-server" ]; then
    echo "Building MCP S3 server..."
    go build -o bin/mcp-s3-server ./cmd/mcp-s3-server
    echo "✓ Build successful"
fi

echo ""
echo "Testing MCP protocol initialization..."
echo ""

# Test tools/list request (should list available tools)
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | timeout 5 ./bin/mcp-s3-server 2>&1 | head -20

echo ""
echo "=== Test Complete ==="
echo ""
echo "If you see tool definitions above (list_objects, get_object), the server is working!"
echo ""
echo "To test with real S3 bucket:"
echo "  1. Configure AWS credentials: export AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=..."
echo "  2. Set bucket: export DEFAULT_BUCKET=your-bucket-name"
echo "  3. Run: ./scripts/test-mcp.sh"
