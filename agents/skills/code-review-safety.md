---
name: code-review-safety
description: Safety-aware code review process for automotive software
trigger: When reviewing or generating code for safety-critical components
version: 1.0
---

# Skill: Safety-Aware Code Review

## Purpose
Ensure all code modifications in safety-critical automotive components follow ISO 26262
guidelines and maintain functional safety integrity.

## Pre-Review Checklist
Before reviewing or generating code, verify:
1. [ ] Relevant safety requirements are identified
2. [ ] Static analysis tool configuration exists

## Review Procedure

### Step 1: Identify Safety Impact
- Determine if the change affects a safety-critical path
- Check if the change modifies any safety mechanism (watchdog, assertions, error handling)
- Verify no defensive programming patterns are weakened

### Step 2: Code Quality Gates
- No recursion
- All functions have bounded execution time
- Error paths are explicitly handled (no silent failures)

### Step 3: Traceability Verification
- Each function/module maps to a requirement in `spec.md`
- Unit tests exist for each safety requirement
- Code comments reference requirement IDs where applicable

### Step 4: Static Analysis
Run applicable checks:
```bash
# Example: flutter
flutter analyze

# Example: spring ai
gradlew analyze
```

### Step 5: Report Findings
- Document any safety concerns in the review
- Flag findings by severity: CRITICAL / MAJOR / MINOR
- CRITICAL findings block merge — require human safety engineer sign-off

## Red Flags (Immediate Human Escalation)
- Removal or weakening of assertions/checks
- Changes to interrupt handlers or timing-critical code
- Modifications to communication protocols (CAN, Ethernet)