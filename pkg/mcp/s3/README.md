# S3 MCP Server

A Model Context Protocol (MCP) server that provides AWS S3 storage operations.

## Overview

This MCP server exposes S3 operations as tools that can be called by MCP clients (like Claude Desktop or other LLM applications). It uses stdio transport for communication and JSON-RPC 2.0 protocol.

## Tools

### list_objects

List objects in an S3 bucket with optional prefix filtering and pagination.

**Parameters:**
- `bucket` (required): S3 bucket name
- `prefix` (optional): Prefix to filter objects
- `max_results` (optional): Maximum number of results to return (default: 1000)
- `continuation_token` (optional): Token for pagination

**Response:**
```json
{
  "objects": [
    {
      "key": "path/to/file.pdf",
      "size": 12345,
      "last_modified": "2025-10-09T12:00:00Z",
      "etag": "\"abc123\"",
      "storage_class": "STANDARD"
    }
  ],
  "next_token": "optional_continuation_token",
  "is_truncated": false,
  "object_count": 1
}
```

### get_object

Retrieve an object from S3 bucket.

**Parameters:**
- `bucket` (required): S3 bucket name
- `key` (required): Object key

**Response:**
```json
{
  "content": "base64_encoded_content",
  "content_type": "application/pdf",
  "size": 12345,
  "metadata": {},
  "etag": "\"abc123\""
}
```

## Installation

```bash
go build -o bin/mcp-s3-server ./cmd/mcp-s3-server
```

## Configuration

The server uses AWS SDK default configuration. You can configure it through:

1. **Environment Variables:**
   ```bash
   export AWS_REGION=us-east-1
   export AWS_ACCESS_KEY_ID=your_key
   export AWS_SECRET_ACCESS_KEY=your_secret
   ```

2. **AWS Credentials File:** `~/.aws/credentials`

3. **AWS Config File:** `~/.aws/config`

4. **IAM Role** (when running on EC2/ECS)

## Usage

### Command Line Testing

```bash
# List tools
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | ./bin/mcp-s3-server

# List objects in bucket
echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_objects","arguments":{"bucket":"my-bucket","prefix":"documents/"}}}' | ./bin/mcp-s3-server

# Get object
echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_object","arguments":{"bucket":"my-bucket","key":"documents/file.pdf"}}}' | ./bin/mcp-s3-server
```

### Claude Desktop Integration

Add to your Claude Desktop MCP settings:

```json
{
  "mcpServers": {
    "s3-storage": {
      "command": "/path/to/bin/mcp-s3-server",
      "env": {
        "AWS_REGION": "us-east-1",
        "AWS_ACCESS_KEY_ID": "your_key",
        "AWS_SECRET_ACCESS_KEY": "your_secret"
      }
    }
  }
}
```

## Logging

Logs are written to stderr in structured JSON format using zerolog. The MCP protocol communication happens over stdout/stdin.

Log levels:
- `DEBUG`: Detailed request/response information
- `INFO`: Operation summaries and results
- `ERROR`: Failures and exceptions

## Architecture

```
┌─────────────────────┐
│   MCP Client        │
│  (Claude Desktop)   │
└──────────┬──────────┘
           │ JSON-RPC over stdio
┌──────────▼──────────┐
│  MCP S3 Server      │
│  - Protocol Handler │
│  - Tool Registry    │
└──────────┬──────────┘
           │ AWS SDK
┌──────────▼──────────┐
│    AWS S3 API       │
└─────────────────────┘
```

## Error Handling

The server returns MCP-compliant error responses:

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "error": {
    "code": -32603,
    "message": "failed to get object: NoSuchKey: The specified key does not exist"
  }
}
```

## Development

### Project Structure

```
pkg/mcp/s3/
├── client.go      # S3 client wrapper and tool handlers
└── README.md      # This file

cmd/mcp-s3-server/
└── main.go        # Server entry point
```

### Testing

```bash
# Run basic protocol test
./scripts/test-mcp-basic.sh

# Run with real S3 bucket (requires AWS credentials)
export DEFAULT_BUCKET=my-bucket
./scripts/test-mcp.sh
```

## Future Enhancements

Additional tools to implement:
- `put_object` - Upload objects to S3
- `update_metadata` - Update object metadata
- `move_object` - Move/rename objects
- `delete_object` - Delete objects
- `get_metadata` - Get object metadata only (no content download)

## References

- [MCP Specification](https://spec.modelcontextprotocol.io/)
- [MCP Go SDK](https://github.com/mark3labs/mcp-go)
- [AWS SDK for Go v2](https://aws.github.io/aws-sdk-go-v2/)
