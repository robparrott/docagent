#!/bin/bash
set -e

echo "Testing MCP S3 Server..."

# Check if server binary exists
if [ ! -f "bin/mcp-s3-server" ]; then
    echo "Building MCP S3 server..."
    go build -o bin/mcp-s3-server cmd/mcp-s3-server/main.go
fi

# Test list_objects tool
echo ""
echo "Testing list_objects..."
echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_objects","arguments":{"bucket":"'$DEFAULT_BUCKET'","prefix":"unprocessed/","max_results":10}}}' | ./bin/mcp-s3-server

echo ""
echo "MCP server test complete!"
