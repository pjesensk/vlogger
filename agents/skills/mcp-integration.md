---
name: mcp-integration
description: Guidelines for using and creating MCP server integrations
trigger: When connecting to external tools, databases, or services
version: 1.0
---

# Skill: MCP Integration Guide

## Purpose
Provide guidelines for leveraging the Model Context Protocol (MCP) to connect AI agents
with external tools, proprietary systems, and development infrastructure.

## When to Use MCP
- Accessing proprietary tool data (PLM, requirements databases, simulation tools)
- Interacting with Git/GitHub/GitLab for PR creation and review
- Running containerized builds and test environments
- Querying databases (PostgreSQL, measurement data stores)
- Interfacing with CI/CD pipelines

## Procedure for Adding a New MCP Server

### Step 1: Identify the Need
- What external system needs to be accessed?
- What operations are required (read-only vs. read-write)?
- What authentication/credentials are needed?
- What is the security classification of the data?

### Step 2: Check Existing Servers
- Review `.vscode/mcp.json` for already-configured servers
- Check community MCP server registries for existing implementations
- Assess if an existing server can be extended

### Step 3: Configure the Server
Add to `.vscode/mcp.json`:
```json
{
  "servers": {
    "server-name": {
      "type": "stdio",
      "command": "command-to-start-server",
      "args": ["--relevant", "arguments"],
      "env": {
        "API_KEY": "${env:SERVER_API_KEY}"
      }
    }
  }
}
```

### Step 4: Document in AI_CONTEXT.md
Record:
- Server name and purpose
- Available tools/resources
- Any quirks or limitations discovered
- Security considerations

### Step 5: Test the Integration
- Verify tool discovery works
- Test each exposed tool with sample inputs
- Confirm error handling for edge cases

## Security Rules
- NEVER hardcode credentials in MCP configuration
- Use environment variables or secure vaults for secrets
- For safety-critical tool access, always require Human-in-the-Loop confirmation
- Log all write operations to proprietary systems

## Recommended MCP Servers for Automotive Dev
- **filesystem**: Local file access with sandboxing
- **git**: Git operations (commits, branches, PRs)
- **docker/podman**: Container management for build/test
- **postgres**: Database access for measurement/calibration data
- **brave-search/web**: Research and documentation lookup
