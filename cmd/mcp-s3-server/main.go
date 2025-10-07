package main

import (
	"fmt"
	"os"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

func main() {
	// Setup structured logging (stderr for logs, stdout for MCP protocol)
	zerolog.TimeFieldFormat = zerolog.TimeFormatUnix
	log.Logger = log.Output(zerolog.ConsoleWriter{Out: os.Stderr})

	log.Info().
		Str("component", "mcp-s3-server").
		Str("transport", "stdio").
		Msg("S3 Storage MCP Server starting...")

	// TODO: Phase 1 - Implement MCP server
	fmt.Fprintln(os.Stderr, "MCP S3 Server - coming soon in Phase 1!")
}
