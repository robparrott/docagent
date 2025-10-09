package s3

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"os"

	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/mark3labs/mcp-go/mcp"
	"github.com/rs/zerolog/log"
)

// Client wraps the AWS S3 client and provides MCP tool handlers
type Client struct {
	s3Client *s3.Client
}

// NewClient creates a new S3 client using AWS SDK default configuration
func NewClient(ctx context.Context) (*Client, error) {
	// Load AWS config with support for AWS_PROFILE environment variable
	cfg, err := config.LoadDefaultConfig(ctx,
		config.WithSharedConfigProfile(getAWSProfile()),
	)
	if err != nil {
		return nil, fmt.Errorf("unable to load SDK config: %w", err)
	}

	log.Debug().
		Str("region", cfg.Region).
		Msg("AWS SDK configured")

	return &Client{
		s3Client: s3.NewFromConfig(cfg),
	}, nil
}

// getAWSProfile returns the AWS profile from environment or default
func getAWSProfile() string {
	profile := os.Getenv("AWS_PROFILE")
	if profile == "" {
		profile = "default"
	}
	return profile
}

// parseToolInput parses MCP tool arguments into a typed struct
func parseToolInput(args interface{}, target interface{}) error {
	data, err := json.Marshal(args)
	if err != nil {
		return fmt.Errorf("failed to marshal arguments: %w", err)
	}

	if err := json.Unmarshal(data, target); err != nil {
		return fmt.Errorf("failed to unmarshal arguments: %w", err)
	}

	return nil
}

// formatJSON converts a value to formatted JSON string
func formatJSON(v interface{}) string {
	data, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return fmt.Sprintf("error formatting output: %v", err)
	}
	return string(data)
}

// ListObjectsInput represents the input for list_objects tool
type ListObjectsInput struct {
	Bucket            string  `json:"bucket" jsonschema:"required,description=S3 bucket name"`
	Prefix            string  `json:"prefix,omitempty" jsonschema:"description=Optional prefix to filter objects"`
	MaxResults        *int32  `json:"max_results,omitempty" jsonschema:"description=Maximum number of results (default 1000)"`
	ContinuationToken string  `json:"continuation_token,omitempty" jsonschema:"description=Token for pagination"`
}

// ListObjectsOutput represents the output for list_objects tool
type ListObjectsOutput struct {
	Objects      []ObjectInfo `json:"objects"`
	NextToken    *string      `json:"next_token,omitempty"`
	IsTruncated  bool         `json:"is_truncated"`
	ObjectCount  int          `json:"object_count"`
}

// ObjectInfo represents metadata about an S3 object
type ObjectInfo struct {
	Key          string            `json:"key"`
	Size         int64             `json:"size"`
	LastModified string            `json:"last_modified"`
	ETag         string            `json:"etag,omitempty"`
	StorageClass string            `json:"storage_class,omitempty"`
}

// HandleListObjects handles the list_objects tool request
func (c *Client) HandleListObjects(ctx context.Context, mcpRequest mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	// Parse input from MCP request
	var request ListObjectsInput
	if err := parseToolInput(mcpRequest.Params.Arguments, &request); err != nil {
		return nil, fmt.Errorf("failed to parse input: %w", err)
	}

	log.Debug().
		Str("bucket", request.Bucket).
		Str("prefix", request.Prefix).
		Msg("Listing S3 objects")

	input := &s3.ListObjectsV2Input{
		Bucket: &request.Bucket,
	}

	if request.Prefix != "" {
		input.Prefix = &request.Prefix
	}

	if request.MaxResults != nil {
		input.MaxKeys = request.MaxResults
	}

	if request.ContinuationToken != "" {
		input.ContinuationToken = &request.ContinuationToken
	}

	result, err := c.s3Client.ListObjectsV2(ctx, input)
	if err != nil {
		log.Error().Err(err).
			Str("bucket", request.Bucket).
			Msg("Failed to list objects")
		return nil, fmt.Errorf("failed to list objects: %w", err)
	}

	objects := make([]ObjectInfo, 0, len(result.Contents))
	for _, obj := range result.Contents {
		objInfo := ObjectInfo{
			Key:          *obj.Key,
			Size:         *obj.Size,
			LastModified: obj.LastModified.String(),
		}

		if obj.ETag != nil {
			objInfo.ETag = *obj.ETag
		}

		if obj.StorageClass != "" {
			objInfo.StorageClass = string(obj.StorageClass)
		}

		objects = append(objects, objInfo)
	}

	output := &ListObjectsOutput{
		Objects:     objects,
		IsTruncated: *result.IsTruncated,
		ObjectCount: len(objects),
	}

	if result.NextContinuationToken != nil {
		output.NextToken = result.NextContinuationToken
	}

	log.Info().
		Str("bucket", request.Bucket).
		Int("count", len(objects)).
		Bool("truncated", *result.IsTruncated).
		Msg("Successfully listed objects")

	// Convert output to MCP result
	return &mcp.CallToolResult{
		Content: []mcp.Content{
			mcp.NewTextContent(formatJSON(output)),
		},
	}, nil
}

// GetObjectInput represents the input for get_object tool
type GetObjectInput struct {
	Bucket string `json:"bucket" jsonschema:"required,description=S3 bucket name"`
	Key    string `json:"key" jsonschema:"required,description=Object key"`
}

// GetObjectOutput represents the output for get_object tool
type GetObjectOutput struct {
	Content     string            `json:"content"`
	ContentType string            `json:"content_type"`
	Size        int64             `json:"size"`
	Metadata    map[string]string `json:"metadata,omitempty"`
	ETag        string            `json:"etag,omitempty"`
}

// HandleGetObject handles the get_object tool request
func (c *Client) HandleGetObject(ctx context.Context, mcpRequest mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	// Parse input from MCP request
	var request GetObjectInput
	if err := parseToolInput(mcpRequest.Params.Arguments, &request); err != nil {
		return nil, fmt.Errorf("failed to parse input: %w", err)
	}

	log.Debug().
		Str("bucket", request.Bucket).
		Str("key", request.Key).
		Msg("Getting S3 object")

	input := &s3.GetObjectInput{
		Bucket: &request.Bucket,
		Key:    &request.Key,
	}

	result, err := c.s3Client.GetObject(ctx, input)
	if err != nil {
		log.Error().Err(err).
			Str("bucket", request.Bucket).
			Str("key", request.Key).
			Msg("Failed to get object")
		return nil, fmt.Errorf("failed to get object: %w", err)
	}
	defer result.Body.Close()

	// Read object content
	content, err := io.ReadAll(result.Body)
	if err != nil {
		log.Error().Err(err).Msg("Failed to read object body")
		return nil, fmt.Errorf("failed to read object body: %w", err)
	}

	// Encode content as base64
	encodedContent := base64.StdEncoding.EncodeToString(content)

	output := &GetObjectOutput{
		Content:     encodedContent,
		Size:        *result.ContentLength,
	}

	if result.ContentType != nil {
		output.ContentType = *result.ContentType
	}

	if result.ETag != nil {
		output.ETag = *result.ETag
	}

	if result.Metadata != nil {
		output.Metadata = result.Metadata
	}

	log.Info().
		Str("bucket", request.Bucket).
		Str("key", request.Key).
		Int64("size", output.Size).
		Str("content_type", output.ContentType).
		Msg("Successfully retrieved object")

	// Convert output to MCP result
	return &mcp.CallToolResult{
		Content: []mcp.Content{
			mcp.NewTextContent(formatJSON(output)),
		},
	}, nil
}
