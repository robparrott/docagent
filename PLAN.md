# DocAgent Project Plan

**Agentic document processing system with coordinator pattern and S3 storage via MCP**

---

## 📋 Project Overview

### Purpose
Explore agentic patterns and Model Context Protocol (MCP) through a practical document processing use case: categorizing, extracting metadata, and organizing a large collection of scanned PDF documents.

### Scope
- **Scale**: Start with ~50-100 documents, architecture supports 10K+ documents
- **Use Case**: Scanned documents in S3 with inconsistent filenames, no guaranteed OCR, potential duplicates
- **Learning Goals**: Agentic coordinator patterns, MCP server development, Go concurrency for agent pools

### Technology Stack
- **Language**: Go (concurrency, performance, type safety)
- **Storage**: AWS S3 (via custom MCP server)
- **LLM**: Claude API (zero-shot classification and metadata extraction)
- **Architecture**: Coordinator + worker agent pools with channel-based communication

---

## 🏗️ System Architecture

### Component Overview

```
┌─────────────────────────────────────────────────────────────┐
│                    Coordinator Agent                         │
│  - Work distribution                                         │
│  - Pipeline orchestration                                    │
│  - Results aggregation                                       │
└────────┬────────────────────────────────────────────────────┘
         │
         ├──> OCR Worker Pool (3 goroutines)
         │    └──> Extract text from PDFs
         │
         ├──> Classification Worker Pool (2 goroutines)
         │    └──> Categorize documents (LLM zero-shot)
         │
         ├──> Metadata Worker Pool (2 goroutines)
         │    └──> Extract entities, dates, key info
         │
         └──> Duplicate Detection Agent
              └──> Hash-based + semantic similarity

                         ▼
              ┌──────────────────────┐
              │   S3 Storage MCP     │
              │   - list_objects     │
              │   - get_object       │
              │   - put_object       │
              │   - update_metadata  │
              │   - move_object      │
              └──────────────────────┘
                         ▼
                    AWS S3 Bucket
```

### Communication Flow

```
1. Coordinator → MCP: list_objects("unprocessed/") → [doc1.pdf, doc2.pdf, ...]

2. Coordinator → OCR Workers (via channel): DocumentProcessRequest
   OCR Worker → MCP: get_object(doc1.pdf) → PDF content
   OCR Worker → PDF extraction → text
   OCR Worker → Coordinator (via channel): OCRResult

3. Coordinator → Classification Workers: OCRResult
   Classifier → Claude API: zero-shot prompt
   Classifier → Coordinator: ClassificationResult

4. Coordinator → Metadata Workers: OCRResult
   Metadata Worker → Claude API: extraction prompt
   Metadata Worker → Coordinator: MetadataExtractionResult

5. Coordinator → Aggregation:
   - Combine OCRResult + ClassificationResult + MetadataExtractionResult
   - Generate metadata JSON

6. Coordinator → MCP:
   - put_object(doc1.pdf.meta.json, metadata)
   - update_metadata(doc1.pdf, {category: "receipt", processed: "true"})
   - move_object(doc1.pdf, "processed/receipts/doc1.pdf")
```

---

## 🔧 Technical Design

### MCP Server: S3 Storage

**Implementation**: Custom Go MCP server (reusable)

**Tools Exposed**:
```go
1. list_objects
   Input:  { bucket, prefix?, max_results?, continuation_token? }
   Output: { objects: [{key, size, last_modified, metadata}], next_token?, truncated }

2. get_object
   Input:  { bucket, key }
   Output: { content: base64, metadata, content_type, size }

3. put_object
   Input:  { bucket, key, content: base64, content_type?, metadata? }
   Output: { success, version_id?, etag? }

4. get_metadata
   Input:  { bucket, key }
   Output: { metadata, size, last_modified, etag }

5. update_metadata
   Input:  { bucket, key, metadata: {...} }
   Output: { success }

6. move_object
   Input:  { source_bucket, source_key, dest_bucket, dest_key }
   Output: { success }

7. delete_object
   Input:  { bucket, key }
   Output: { success }
```

**Transport**: stdio (JSON-RPC over stdin/stdout)

**AWS Integration**: AWS SDK for Go v2

---

### Agent Communication Protocol

**Message Structure**:
```go
type AgentMessage struct {
    ID            string      `json:"id"`              // Unique message ID (UUID)
    Type          MessageType `json:"type"`            // request|response|error|status
    From          string      `json:"from"`            // Source agent ID
    To            string      `json:"to"`              // Destination agent ID
    Timestamp     time.Time   `json:"timestamp"`       // Message creation time
    CorrelationID string      `json:"correlation_id"`  // Link request/response
    Payload       Payload     `json:"payload"`         // Specific payload type
}

type MessageType string
const (
    MsgTypeRequest  MessageType = "request"
    MsgTypeResponse MessageType = "response"
    MsgTypeError    MessageType = "error"
    MsgTypeStatus   MessageType = "status"
)
```

**Payload Types**:
```go
// Work distribution
type DocumentProcessRequest struct {
    DocumentID string `json:"document_id"`
    S3Bucket   string `json:"s3_bucket"`
    S3Key      string `json:"s3_key"`
    Priority   int    `json:"priority"`
}

// OCR results
type OCRResult struct {
    DocumentID string  `json:"document_id"`
    Text       string  `json:"text"`
    Confidence float64 `json:"confidence"`
    PageCount  int     `json:"page_count"`
    Error      string  `json:"error,omitempty"`
}

// Classification results
type ClassificationResult struct {
    DocumentID string  `json:"document_id"`
    Category   string  `json:"category"`        // receipt|correspondence|form|article|misc
    Confidence float64 `json:"confidence"`      // 0.0-1.0
    Reasoning  string  `json:"reasoning"`       // LLM explanation
}

// Metadata extraction results
type MetadataExtractionResult struct {
    DocumentID string                 `json:"document_id"`
    Metadata   map[string]interface{} `json:"metadata"`
    Entities   []string               `json:"entities"`    // People, orgs, places
    Dates      []time.Time            `json:"dates"`       // Detected dates
}

// Aggregated final result
type DocumentProcessingComplete struct {
    DocumentID       string                   `json:"document_id"`
    OriginalKey      string                   `json:"original_key"`
    NewKey           string                   `json:"new_key"`
    Category         string                   `json:"category"`
    Metadata         map[string]interface{}   `json:"metadata"`
    ProcessingTime   time.Duration            `json:"processing_time"`
    Success          bool                     `json:"success"`
    Error            string                   `json:"error,omitempty"`
}
```

**Channel Architecture**:
```go
// Work distribution channels
ocrWorkChan    := make(chan DocumentProcessRequest, 100)
classWorkChan  := make(chan OCRResult, 100)
metaWorkChan   := make(chan OCRResult, 100)

// Results collection channels
ocrResultsChan   := make(chan OCRResult, 100)
classResultsChan := make(chan ClassificationResult, 100)
metaResultsChan  := make(chan MetadataExtractionResult, 100)

// Completion tracking
completionChan := make(chan DocumentProcessingComplete, 100)
```

---

### Agent Implementations

#### 1. Coordinator Agent

**Responsibilities**:
- Discover unprocessed documents (MCP list_objects)
- Create work queue
- Spawn and manage worker pools
- Route results between pipeline stages
- Aggregate final results
- Store metadata and organize documents
- Track progress and handle errors

**Key Methods**:
```go
func (c *Coordinator) Initialize() error
func (c *Coordinator) DiscoverDocuments() ([]DocumentInfo, error)
func (c *Coordinator) SpawnWorkerPools() error
func (c *Coordinator) DistributeWork(docs []DocumentInfo) error
func (c *Coordinator) CollectAndRoute() error
func (c *Coordinator) AggregateResults(docID string) (*DocumentProcessingComplete, error)
func (c *Coordinator) StoreAndOrganize(result *DocumentProcessingComplete) error
func (c *Coordinator) Shutdown() error
```

#### 2. OCR Worker Agent

**Responsibilities**:
- Listen on work channel for DocumentProcessRequest
- Fetch document from S3 (MCP get_object)
- Extract text from PDF (using Go PDF library)
- Calculate confidence score
- Send OCRResult to results channel

**Implementation Notes**:
- Worker pool size: 3 goroutines
- PDF library: `github.com/ledongthuc/pdf` or similar
- Fallback: If no text found, flag for external OCR
- Timeout: 30 seconds per document

#### 3. Classification Worker Agent

**Responsibilities**:
- Listen on classification work channel for OCRResult
- Send text to Claude API with zero-shot prompt
- Parse category and confidence from response
- Send ClassificationResult to results channel

**Categories**:
- `receipt`: Purchase receipts, invoices
- `correspondence`: Letters, emails, memos
- `form`: Tax forms, applications, contracts
- `article`: Articles, reports, publications
- `misc`: Uncategorizable documents

**Zero-shot Prompt Template**:
```
Classify this document into one of the following categories:
- receipt: Purchase receipts, invoices
- correspondence: Letters, emails, memos
- form: Tax forms, applications, contracts
- article: Articles, reports, publications
- misc: Uncategorizable documents

Document text:
{text}

Respond in JSON format:
{
  "category": "<category>",
  "confidence": <0.0-1.0>,
  "reasoning": "<brief explanation>"
}
```

#### 4. Metadata Extraction Worker Agent

**Responsibilities**:
- Listen on metadata work channel for OCRResult
- Send text to Claude API with extraction prompt
- Parse entities, dates, key-value metadata
- Send MetadataExtractionResult to results channel

**Extraction Prompt Template**:
```
Extract structured metadata from this document:

Document text:
{text}

Extract:
1. Dates (any date references)
2. Entities (people, organizations, places)
3. Key metadata (amounts, IDs, reference numbers)

Respond in JSON format:
{
  "dates": ["2024-01-15", ...],
  "entities": ["John Doe", "Acme Corp", ...],
  "metadata": {
    "amount": "$123.45",
    "invoice_id": "INV-001",
    ...
  }
}
```

#### 5. Duplicate Detection Agent

**Responsibilities**:
- Compare documents for duplicates
- Phase 1: Hash-based (exact duplicates)
- Phase 2: Semantic similarity (near duplicates)
- Mark duplicates in metadata

**Implementation**:
- SHA-256 hash of PDF content
- Store hashes in map for O(1) lookup
- Future: Vector embeddings + cosine similarity

---

## 📁 Project Structure

```
docagent/
├── go.mod                        # Go module definition
├── go.sum                        # Dependency checksums
├── README.md                     # Project documentation
├── PLAN.md                       # This file
├── .gitignore                    # Git ignore patterns
├── .env.example                  # Example environment variables
│
├── cmd/
│   ├── coordinator/              # Coordinator binary
│   │   └── main.go
│   └── mcp-s3-server/            # S3 MCP server binary
│       └── main.go
│
├── internal/
│   ├── agents/
│   │   ├── agent.go              # Base agent interface
│   │   ├── coordinator.go        # Coordinator implementation
│   │   ├── ocr_agent.go          # OCR worker pool
│   │   ├── classifier_agent.go   # Classification worker pool
│   │   ├── metadata_agent.go     # Metadata extraction pool
│   │   └── duplicate_agent.go    # Duplicate detection
│   │
│   ├── messages/
│   │   ├── types.go              # Core message types
│   │   └── payloads.go           # Payload definitions
│   │
│   ├── storage/
│   │   ├── mcp_client.go         # MCP client for S3 operations
│   │   └── types.go              # Storage-related types
│   │
│   ├── llm/
│   │   ├── client.go             # Claude API client
│   │   └── prompts.go            # Prompt templates
│   │
│   └── logging/
│       └── logger.go             # Structured logging (zerolog)
│
├── pkg/
│   └── mcp/
│       ├── server/
│       │   ├── server.go         # MCP server framework
│       │   ├── transport.go      # stdio transport implementation
│       │   ├── protocol.go       # JSON-RPC protocol handling
│       │   └── tools.go          # Tool registration system
│       └── s3/
│           ├── handlers.go       # S3 tool handlers
│           ├── client.go         # AWS S3 client wrapper
│           └── types.go          # S3-specific types
│
├── config/
│   └── server.json               # MCP server configuration
│
└── scripts/
    ├── setup.sh                  # Environment setup script
    └── test-mcp.sh               # MCP server testing script
```

---

## 🔐 Configuration

### Environment Variables

```bash
# AWS Configuration
AWS_REGION=us-east-1
AWS_ACCESS_KEY_ID=<key>
AWS_SECRET_ACCESS_KEY=<secret>
DEFAULT_BUCKET=my-documents-bucket

# Claude API
ANTHROPIC_API_KEY=<key>
CLAUDE_MODEL=claude-3-5-sonnet-20241022

# Worker Configuration
OCR_WORKERS=3
CLASSIFICATION_WORKERS=2
METADATA_WORKERS=2

# Processing Configuration
MAX_DOCUMENT_SIZE_MB=10
PROCESSING_TIMEOUT_SECONDS=300
BATCH_SIZE=50

# Logging
LOG_LEVEL=info
LOG_FORMAT=json
```

### MCP Server Configuration (config/server.json)

```json
{
  "name": "s3-storage",
  "version": "0.1.0",
  "description": "AWS S3 storage operations via MCP",
  "transport": "stdio",
  "tools": [
    {
      "name": "list_objects",
      "description": "List objects in S3 bucket with optional prefix filtering",
      "inputSchema": {
        "type": "object",
        "properties": {
          "bucket": {"type": "string"},
          "prefix": {"type": "string"},
          "max_results": {"type": "integer", "default": 1000}
        },
        "required": ["bucket"]
      }
    }
  ]
}
```

---

## 📊 Logging Strategy

### Structured Logging (zerolog)

**Log Levels**:
- `DEBUG`: Message contents, detailed flow
- `INFO`: Major operations, status updates, results
- `WARN`: Non-critical errors, retries, fallbacks
- `ERROR`: Critical errors, failures, exceptions

**Log Fields**:
```go
// Coordinator logs
log.Info().
    Str("component", "coordinator").
    Str("action", "spawn_workers").
    Int("worker_count", 3).
    Str("worker_type", "ocr").
    Msg("Spawning worker pool")

// Worker logs
log.Info().
    Str("component", "ocr_worker").
    Str("agent_id", "ocr-worker-001").
    Str("document_id", "doc-123").
    Str("s3_key", "unprocessed/scan001.pdf").
    Msg("Processing document")

log.Info().
    Str("component", "ocr_worker").
    Str("agent_id", "ocr-worker-001").
    Str("document_id", "doc-123").
    Float64("confidence", 0.94).
    Int("page_count", 3).
    Dur("duration_ms", elapsed).
    Msg("OCR complete")

// MCP operation logs
log.Debug().
    Str("component", "mcp_client").
    Str("tool", "get_object").
    Str("bucket", bucket).
    Str("key", key).
    Msg("MCP request")

log.Debug().
    Str("component", "mcp_client").
    Str("tool", "get_object").
    Int("content_size", len(content)).
    Dur("duration_ms", elapsed).
    Msg("MCP response")
```

---

## 🚀 Implementation Roadmap

### Phase 1: MCP Server Foundation (Week 1)
**Goal**: Working S3 MCP server with basic operations

- [ ] Research Go MCP SDK and protocol
- [ ] Set up project structure
- [ ] Initialize Go module with dependencies
- [ ] Implement MCP server framework (stdio transport, JSON-RPC)
- [ ] Implement AWS S3 client wrapper
- [ ] Implement `list_objects` tool
- [ ] Implement `get_object` tool
- [ ] Add structured logging
- [ ] Test with sample S3 bucket
- [ ] Document MCP server usage

**Deliverable**: MCP server binary that can list and retrieve PDFs from S3

---

### Phase 2: Agent Framework (Week 1-2)
**Goal**: Coordinator + single worker, end-to-end flow

- [ ] Define message types and payloads
- [ ] Implement base agent interface
- [ ] Implement MCP client for coordinator
- [ ] Create coordinator skeleton
- [ ] Implement single OCR worker (no pool yet)
- [ ] Set up channel-based communication
- [ ] Test end-to-end: discover → fetch → extract text → log
- [ ] Add comprehensive logging

**Deliverable**: Coordinator that processes one document through OCR stage

---

### Phase 3: Worker Pools & Pipeline (Week 2)
**Goal**: Multi-stage pipeline with parallel workers

- [ ] Implement OCR worker pool (3 goroutines)
- [ ] Implement classification worker pool (2 goroutines)
- [ ] Implement metadata worker pool (2 goroutines)
- [ ] Implement result routing between stages
- [ ] Add progress tracking
- [ ] Handle errors and retries
- [ ] Test with batch of 10 documents

**Deliverable**: Full pipeline processing multiple documents in parallel

---

### Phase 4: LLM Integration (Week 3)
**Goal**: Classification and metadata extraction via Claude API

- [ ] Implement Claude API client
- [ ] Create zero-shot classification prompts
- [ ] Create metadata extraction prompts
- [ ] Integrate LLM into classifier workers
- [ ] Integrate LLM into metadata workers
- [ ] Handle LLM errors and rate limits
- [ ] Test classification accuracy
- [ ] Tune prompts based on results

**Deliverable**: Documents classified and metadata extracted automatically

---

### Phase 5: Storage & Organization (Week 3-4)
**Goal**: Complete document organization system

- [ ] Implement `put_object` MCP tool
- [ ] Implement `update_metadata` MCP tool
- [ ] Implement `move_object` MCP tool
- [ ] Generate metadata sidecar JSON
- [ ] Store metadata in S3
- [ ] Organize documents by category
- [ ] Implement duplicate detection (hash-based)
- [ ] Test full workflow with 50-100 documents

**Deliverable**: Fully automated document processing and organization

---

### Phase 6: Refinement & Testing (Week 4)
**Goal**: Production-ready system

- [ ] Add resumability (checkpoint/restart)
- [ ] Optimize worker pool sizing
- [ ] Add metrics and statistics
- [ ] Improve error handling
- [ ] Add integration tests
- [ ] Document configuration options
- [ ] Create deployment guide
- [ ] Performance testing with larger batches

**Deliverable**: Robust, documented, production-ready system

---

## 🎓 Learning Outcomes

### Agentic Patterns
- ✅ Coordinator pattern for work orchestration
- ✅ Worker pools with goroutines
- ✅ Channel-based agent communication
- ✅ Message-passing architecture
- ✅ Pipeline stages with result routing
- ✅ Error handling and retry logic

### MCP Integration
- ✅ Custom MCP server development
- ✅ JSON-RPC protocol implementation
- ✅ Tool registration and handler patterns
- ✅ stdio transport for process communication
- ✅ MCP client implementation in Go
- ✅ Reusable MCP server design

### Go Concurrency
- ✅ Goroutines for parallel workers
- ✅ Channels for communication
- ✅ Select statements for multiplexing
- ✅ WaitGroups for synchronization
- ✅ Context for cancellation
- ✅ Structured concurrency patterns

### Document Processing
- ✅ PDF text extraction
- ✅ LLM-based classification
- ✅ Metadata extraction
- ✅ Duplicate detection
- ✅ Document organization

---

## 🔮 Future Enhancements

### Beyond Initial Scope
- [ ] Near-duplicate detection with vector embeddings
- [ ] Human-in-the-loop for uncertain classifications
- [ ] Web UI for search and review
- [ ] Support for Google Drive storage backend
- [ ] OCR integration for images (Tesseract, Google Vision)
- [ ] Multi-language document support
- [ ] Advanced duplicate detection (visual similarity)
- [ ] Document clustering and auto-categorization
- [ ] Full-text search index (Elasticsearch)
- [ ] Batch processing dashboard
- [ ] Cost tracking and optimization

---

## 📚 Dependencies

### Core Dependencies
```
github.com/aws/aws-sdk-go-v2                    # AWS SDK for S3 operations
github.com/aws/aws-sdk-go-v2/config             # AWS configuration
github.com/aws/aws-sdk-go-v2/service/s3         # S3 client
github.com/rs/zerolog                           # Structured logging
github.com/google/uuid                          # UUID generation
github.com/ledongthuc/pdf                       # PDF text extraction (or alternative)
```

### MCP SDK
- Research: Existing Go MCP SDK or implement JSON-RPC directly

### Claude API
- `github.com/anthropics/anthropic-sdk-go` (if available) or HTTP client

---

## ✅ Success Criteria

### Minimum Viable Product (MVP)
- [ ] Process 50-100 PDF documents from S3
- [ ] Classify into 5 categories with >80% accuracy
- [ ] Extract basic metadata (dates, entities)
- [ ] Detect exact duplicates
- [ ] Store metadata as sidecar JSON
- [ ] Organize documents by category in S3
- [ ] Comprehensive structured logging
- [ ] Handle errors gracefully

### Stretch Goals
- [ ] Process 1000+ documents efficiently
- [ ] Near-duplicate detection with embeddings
- [ ] Human review interface for uncertain cases
- [ ] Google Drive support via MCP
- [ ] Cost optimization (LLM caching, batching)

---

## 📖 References

### MCP Protocol
- MCP Specification: https://spec.modelcontextprotocol.io/
- MCP Documentation: https://modelcontextprotocol.io/

### AWS SDK
- AWS SDK for Go v2: https://aws.github.io/aws-sdk-go-v2/

### Go Concurrency
- Go Concurrency Patterns: https://go.dev/blog/pipelines
- Effective Go: https://go.dev/doc/effective_go

### Claude API
- Anthropic API Documentation: https://docs.anthropic.com/

---

## 🏁 Current Status & Next Steps

### ✅ Completed (Setup Phase)
- [x] Architecture design and planning (PLAN.md)
- [x] Project structure created (cmd, internal, pkg directories)
- [x] Go module initialized (github.com/robparrott/docagent)
- [x] Configuration files (.env.example, config/server.json)
- [x] Git repository initialized
- [x] GitHub repository created: https://github.com/robparrott/docagent
- [x] Initial commit and push to GitHub
- [x] Setup and testing scripts (scripts/setup.sh, scripts/test-mcp.sh)

### ✅ Phase 1 Complete: MCP Server Foundation

**Completed:**
- [x] Researched Go MCP SDK (using mark3labs/mcp-go v0.41.1)
- [x] Implemented MCP server framework with stdio transport and JSON-RPC protocol
- [x] Implemented AWS S3 client wrapper using AWS SDK v2
- [x] Implemented `list_objects` tool with pagination support
- [x] Implemented `get_object` tool with base64 encoding
- [x] Added structured logging with zerolog
- [x] Tested protocol compliance (tools/list works correctly)
- [x] Documented MCP server usage in pkg/mcp/s3/README.md

**Deliverable:** ✅ MCP server binary at `bin/mcp-s3-server` that can list and retrieve PDFs from S3

**Key Files Created:**
- `cmd/mcp-s3-server/main.go` - Server entry point (84 lines)
- `pkg/mcp/s3/client.go` - S3 client and tool handlers (244 lines)
- `pkg/mcp/s3/README.md` - Comprehensive documentation
- `scripts/test-mcp-basic.sh` - Protocol testing script

**Next:** Ready to begin Phase 2 - Agent Framework

### 🎯 Ready to Begin: Phase 2 - Agent Framework

**Goal:** Coordinator + single worker, end-to-end flow

**Next Steps:**
1. Define message types and payloads in `internal/messages/`
2. Implement base agent interface
3. Implement MCP client for coordinator
4. Create coordinator skeleton
5. Implement single OCR worker (no pool yet)
6. Set up channel-based communication
7. Test end-to-end: discover → fetch → extract text → log

### 📋 Phase 2 Checklist
- [ ] Define message types and payloads
- [ ] Implement base agent interface
- [ ] Implement MCP client for coordinator
- [ ] Create coordinator skeleton
- [ ] Implement single OCR worker (no pool yet)
- [ ] Set up channel-based communication
- [ ] Test end-to-end: discover → fetch → extract text → log
- [ ] Add comprehensive logging

---

*Last Updated: 2025-10-08*
