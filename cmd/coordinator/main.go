package main

import (
	"fmt"
	"os"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

func main() {
	// Setup structured logging
	zerolog.TimeFieldFormat = zerolog.TimeFormatUnix
	log.Logger = log.Output(zerolog.ConsoleWriter{Out: os.Stderr})

	log.Info().
		Str("component", "coordinator").
		Msg("DocAgent Coordinator starting...")

	// TODO: Phase 2 - Implement coordinator logic
	fmt.Println("Coordinator agent - coming soon in Phase 2!")
}
