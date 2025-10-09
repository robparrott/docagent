package main

import (
	"context"
	"os"

	"github.com/mark3labs/mcp-go/mcp"
	"github.com/mark3labs/mcp-go/server"
	"github.com/robparrott/docagent/pkg/mcp/s3"
	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

func main() {
	// Initialize structured logging (stderr for logs, stdout for MCP protocol)
	zerolog.TimeFieldFormat = zerolog.TimeFormatUnix
	log.Logger = log.Output(zerolog.ConsoleWriter{Out: os.Stderr})

	ctx := context.Background()

	// Initialize S3 client
	s3Client, err := s3.NewClient(ctx)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to initialize S3 client")
	}

	log.Info().Msg("S3 client initialized successfully")

	// Create MCP server
	mcpServer := server.NewMCPServer(
		"s3-storage",
		"0.1.0",
		server.WithToolCapabilities(true),
	)

	log.Info().
		Str("name", "s3-storage").
		Str("version", "0.1.0").
		Msg("MCP server created")

	// Register list_objects tool
	listObjectsTool := mcp.NewTool("list_objects",
		mcp.WithDescription("List objects in S3 bucket with optional prefix filtering"),
		mcp.WithString("bucket",
			mcp.Required(),
			mcp.Description("S3 bucket name"),
		),
		mcp.WithString("prefix",
			mcp.Description("Optional prefix to filter objects"),
		),
		mcp.WithNumber("max_results",
			mcp.Description("Maximum number of results to return (default: 1000)"),
		),
		mcp.WithString("continuation_token",
			mcp.Description("Token for pagination"),
		),
	)

	mcpServer.AddTool(listObjectsTool, s3Client.HandleListObjects)
	log.Info().Str("tool", "list_objects").Msg("Tool registered")

	// Register get_object tool
	getObjectTool := mcp.NewTool("get_object",
		mcp.WithDescription("Retrieve an object from S3 bucket"),
		mcp.WithString("bucket",
			mcp.Required(),
			mcp.Description("S3 bucket name"),
		),
		mcp.WithString("key",
			mcp.Required(),
			mcp.Description("Object key"),
		),
	)

	mcpServer.AddTool(getObjectTool, s3Client.HandleGetObject)
	log.Info().Str("tool", "get_object").Msg("Tool registered")

	// Start server with stdio transport
	log.Info().Msg("Starting MCP server with stdio transport...")

	if err := server.ServeStdio(mcpServer); err != nil {
		log.Fatal().Err(err).Msg("Server error")
	}
}
