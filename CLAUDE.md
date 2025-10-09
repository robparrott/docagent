# Claude Code Instructions for DocAgent

## 🔒 CRITICAL: Source Control Security

**NO CONFIDENTIAL INFORMATION IN SOURCE CONTROL - EVER**

This is a **public GitHub repository**. The following must NEVER be committed:

### ❌ Never Commit
- Real AWS account IDs
- Real AWS access keys or secrets
- Real IAM user names
- Real S3 bucket names
- Real API keys (Anthropic, etc.)
- Email addresses
- Personal names or identifiers
- Any `.env` files with real values
- Compiled binaries
- Session summaries with real data

### ✅ Always Use
- Placeholder values: `YOUR_BUCKET_NAME`, `your-account-id`, `AKIA...`
- Environment variables: `$AWS_PROFILE`, `$BUCKET_NAME`
- Template files: `.env.example` with fake values
- Documentation examples: Clearly marked as examples

### 🛡️ Protection Measures

1. **Before ANY commit:**
   - Scan all staged files for real credentials
   - Verify `.gitignore` is protecting sensitive files
   - Check for account IDs, bucket names, user names
   - Confirm all values are boilerplate/placeholders

2. **Gitignore Requirements:**
   - `.env` and `.env.local` - ALWAYS
   - `bin/` and build artifacts
   - Session summaries and completion files
   - Any files with `-complete.md` or `-summary.md` suffixes
   - MCP state directories

3. **Documentation:**
   - Use generic examples only
   - Mark all credentials as `...` or `<placeholder>`
   - Never reference real resources by name

## Project Context

This project implements an agentic document processing system (DocAgent) using:
- Go for high-performance concurrent processing
- MCP (Model Context Protocol) for S3 integration
- Claude API for classification and metadata extraction
- AWS S3 for document storage

The architecture uses coordinator + worker agent pools with channel-based communication.

## Development Guidelines

- Maintain least-privilege IAM policies
- Use structured logging (zerolog)
- Follow Go best practices
- Test with real S3 but protect credentials
- Document security patterns

---

**Remember: This repository is PUBLIC. Security first, always.**
