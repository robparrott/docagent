#!/bin/bash
set -e

echo "Setting up DocAgent development environment..."

# Check for Go installation
if ! command -v go &> /dev/null; then
    echo "Error: Go is not installed. Please install Go 1.21 or later."
    exit 1
fi

echo "✓ Go version: $(go version)"

# Check for AWS CLI (optional but recommended)
if command -v aws &> /dev/null; then
    echo "✓ AWS CLI found: $(aws --version)"
else
    echo "⚠ AWS CLI not found (optional)"
fi

# Create .env file if it doesn't exist
if [ ! -f .env ]; then
    echo "Creating .env from .env.example..."
    cp .env.example .env
    echo "✓ Created .env file - please update with your credentials"
else
    echo "✓ .env file exists"
fi

# Download dependencies
echo "Downloading Go dependencies..."
go mod download

echo ""
echo "Setup complete! Next steps:"
echo "1. Update .env with your AWS and Anthropic credentials"
echo "2. Review PLAN.md for the implementation roadmap"
echo "3. Start with Phase 1: go run cmd/mcp-s3-server/main.go"
