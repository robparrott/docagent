# DocAgent

**Agentic document processing system with coordinator pattern and S3 storage via MCP**

## Overview

DocAgent is an exploration of agentic patterns and the Model Context Protocol (MCP) applied to a practical use case: automatically categorizing, extracting metadata from, and organizing large collections of scanned PDF documents.

### Key Features

- **Agentic Architecture**: Coordinator pattern with specialized worker pools
- **Custom MCP Server**: Reusable S3 storage operations via MCP
- **Parallel Processing**: Go concurrency for efficient document processing
- **LLM-Powered**: Zero-shot classification and metadata extraction using Claude
- **Type-Safe Communication**: Struct-based message passing between agents
- **Comprehensive Logging**: Structured logging for full transparency

## Use Case

Process a large collection (~10K+) of scanned documents (PDFs) that:
- Have inconsistent or meaningless filenames
- May or may not have embedded text (OCR status unknown)
- May contain duplicates
- Need to be categorized and organized for searchability

## Architecture

```
Coordinator Agent
  ├─> OCR Worker Pool (parallel text extraction)
  ├─> Classification Worker Pool (LLM categorization)
  ├─> Metadata Worker Pool (entity/date extraction)
  └─> Duplicate Detection Agent (hash + semantic similarity)
          ↓
    S3 Storage MCP Server
          ↓
      AWS S3 Bucket
```

See [PLAN.md](./PLAN.md) for detailed architecture and implementation roadmap.

## Project Structure

```
docagent/
├── cmd/                      # Binaries
│   ├── coordinator/          # Main coordinator agent
│   └── mcp-s3-server/        # S3 MCP server
├── internal/                 # Internal packages
│   ├── agents/               # Agent implementations
│   ├── messages/             # Message types and payloads
│   ├── storage/              # MCP storage client
│   ├── llm/                  # Claude API client
│   └── logging/              # Structured logging
├── pkg/                      # Public packages
│   └── mcp/                  # MCP server framework and S3 tools
├── config/                   # Configuration files
└── scripts/                  # Setup and testing scripts
```

## Getting Started

### Prerequisites

- Go 1.21+
- AWS account with S3 access
- Anthropic API key (for Claude)

### Setup

1. Clone the repository
2. Copy `.env.example` to `.env` and configure:
   ```bash
   AWS_REGION=us-east-1
   AWS_ACCESS_KEY_ID=<your-key>
   AWS_SECRET_ACCESS_KEY=<your-secret>
   DEFAULT_BUCKET=<your-bucket>
   ANTHROPIC_API_KEY=<your-key>
   ```

3. Initialize Go module:
   ```bash
   go mod download
   ```

4. Run the MCP server:
   ```bash
   go run cmd/mcp-s3-server/main.go
   ```

5. Run the coordinator:
   ```bash
   go run cmd/coordinator/main.go
   ```

## Development Roadmap

Current status: **Planning Phase**

- [x] Architecture design
- [x] Project structure
- [ ] Phase 1: MCP Server Foundation
- [ ] Phase 2: Agent Framework
- [ ] Phase 3: Worker Pools & Pipeline
- [ ] Phase 4: LLM Integration
- [ ] Phase 5: Storage & Organization
- [ ] Phase 6: Refinement & Testing

See [PLAN.md](./PLAN.md) for detailed milestones.

## Learning Goals

This project explores:
- Agentic coordinator patterns
- Model Context Protocol (MCP) server development
- Go concurrency patterns (goroutines, channels)
- LLM integration for document understanding
- Structured logging and observability
- Reusable component design

## License

MIT

## References

- [MCP Specification](https://spec.modelcontextprotocol.io/)
- [AWS SDK for Go](https://aws.github.io/aws-sdk-go-v2/)
- [Anthropic API](https://docs.anthropic.com/)
