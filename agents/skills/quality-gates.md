# Cline Skill: Quality Gates

> **Purpose**: Defines the repeatable quality gate procedure for the VLogger project.
> Run after every implementation phase and automatically on git push.
> ALL gates are strictly enforced — no lenient mode.

---

## When to Trigger
- After completing any SDD implementation phase (Phase 5 — MANDATORY)
- Before committing/pushing code to remote
- When `quality-gates.sh` is invoked (manually or via git hook)

## Prerequisites
- `flutter` and `dart` CLIs available (Flutter SDK)
- `java` (JDK 17+) and `gradle` (via wrapper `./gradlew`)
- `gitleaks` — required for secret scanning (`brew install gitleaks`)
- `osv-scanner` — required for vulnerability scanning (`brew install osv-scanner`)

## Enforcement Philosophy
- **Strict only**: Every check is enforced. No warnings-as-acceptable, no lenient mode.
- **Fail fast**: If tests fail, the gate fails immediately — no masking with pipe tricks.
- **No redundancy**: Each tool/test runs exactly once. Coverage is collected in the same test run.
- **Proper exit codes**: Command success/failure is captured correctly via `$?` after variable assignment, not through pipes that swallow exit codes.

## Clean Code Policy (Automotive-Grade)

This project operates under strict automotive software quality standards.
All code changes — whether by human or AI — MUST adhere to these principles:

### Mandatory Practices
1. **No dead code**: Unused fields, methods, imports, and variables must be REMOVED or PROPERLY USED — never just suppressed with underscores or `// ignore` comments
2. **Proper error handling**: Every exception must be caught with specific types where possible. Broad `catch (e)` clauses are only acceptable in boundary layers (BT/OBD communication) where the error space is genuinely unknown
3. **Interface compliance**: When adding to an interface, ALL implementations (including test mocks) must be updated to properly implement the contract — not stub with dummy values
4. **Meaningful state tracking**: Fields that track state (e.g., connected address, session ID) must be both set AND read. If you discover a write-only field, expose it properly through the API rather than deleting it
5. **No shortcuts**: Never take the "path of least resistance" (e.g., removing code to silence a warning). Always understand WHY the code exists and fix it properly
6. **Traceability**: Every change should be traceable to a requirement (FR/NFR) or a quality gate finding. Document the motivation
7. **Safety-first refactoring**: When fixing lint issues, ensure the fix doesn't change runtime behavior. Add a test if the refactoring touches safety-critical logic
8. **File length limit**: No source file may exceed 500 lines. Files > 300 lines should be reviewed for refactoring opportunities
9. **Method length limit**: No method/function may exceed 80 lines. Methods > 50 lines should be reviewed
10. **Cyclomatic complexity limit**: No function may exceed complexity 15. Functions > 10 should be reviewed for simplification
11. **No code duplication**: Identical code blocks (>5 non-trivial lines) appearing in multiple locations must be refactored into shared utilities
12. **No TODO/FIXME/HACK in committed code**: All such markers must be resolved before commit

### When Fixing Quality Gate Findings
- **Unused import** → Remove it (no behavior change)
- **Unused field** → Analyze why it exists. Either expose it through proper API or remove it WITH a comment explaining why it was unnecessary
- **Missing await** → Add `await` or explicitly wrap with `unawaited()` with a comment explaining why fire-and-forget is intentional
- **Deprecated API** → Migrate to the replacement API immediately
- **Type safety violations** → Fix with proper types, never with `dynamic` or casts
- **File too long** → Split into cohesive modules following single-responsibility principle
- **Method too long** → Extract sub-methods with descriptive names
- **High complexity** → Decompose into smaller functions, use early returns, extract guard clauses
- **Code duplication** → Extract shared logic into utility functions/classes

### Anti-Patterns (FORBIDDEN)
- ❌ Adding `// ignore:` comments to suppress warnings without fixing root cause
- ❌ Prefixing unused variables with `_` to hide them from analysis
- ❌ Removing code just because it triggers a warning (without understanding intent)
- ❌ Using `dynamic` to work around type errors
- ❌ Empty catch blocks
- ❌ `print()` in production code (use proper logging framework)
- ❌ Piping command output through `tail` to check exit codes (swallows failures)
- ❌ Running the same test suite multiple times for different checks (combine into single run)

## Quality Gates Checklist (15 Gates)

### Flutter App (`frontend/`)
| # | Gate | Tool | Enforcement |
|---|------|------|-------------|
| 1 | Environment Check | CLI presence | Hard fail if any tool missing |
| 2 | Dependencies | `flutter pub get` | Hard fail |
| 3 | Code Formatting | `dart format --set-exit-if-changed` | Hard fail |
| 4 | Static Analysis | `flutter analyze` | Hard fail (errors + warnings) |
| 5 | Tests + Coverage | `flutter test --coverage` (single run) | Hard fail (tests + coverage threshold) |
| 6 | Code Metrics | Custom awk-based analysis | Hard fail (>500 lines, >80 method, >15 complexity) |

### Backend (`backend/`)
| # | Gate | Tool | Enforcement |
|---|------|------|-------------|
| 7 | Compile | `./gradlew compileJava` | Hard fail |
| 8 | Checkstyle | `./gradlew checkstyleMain` | Hard fail |
| 9 | Tests + Coverage | `./gradlew test jacocoTestReport` | Hard fail (tests + coverage threshold) |
| 10 | SpotBugs | `./gradlew spotbugsMain` | Hard fail |
| 11 | Code Metrics | Custom awk-based analysis | Hard fail (>500 lines, >80 method) |

### Repository-Wide
| # | Gate | Tool | Enforcement |
|---|------|------|-------------|
| 12 | Vulnerability Scan | `osv-scanner` | Hard fail (any CVE) |
| 13 | Secret Scanning | `gitleaks detect` | Hard fail |
| 14 | Git Hygiene | grep/find | Hard fail (conflicts, large files, TODOs) |
| 15 | Code Duplication | Custom hash-based detection | Hard fail (>5 duplicated blocks) |

## Key Technical Decisions

### Proper Exit Code Capture
```bash
# CORRECT: Capture output into variable, check $? separately
TEST_OUTPUT=$(cd "$DIR" && ./gradlew test 2>&1)
TEST_EXIT=$?
echo "$TEST_OUTPUT" | tail -10
if [ $TEST_EXIT -eq 0 ]; then ...

# WRONG: Pipe swallows exit code — tail always returns 0
if (cd "$DIR" && ./gradlew test 2>&1 | tail -10); then ...
```

### Single Test Execution (No Redundancy)
- Flutter tests run ONCE with `--coverage` flag (provides both pass/fail AND coverage)
- Backend tests run ONCE via `./gradlew test jacocoTestReport` (JaCoCo is `finalizedBy` test task)

## Configuration Files
| File | Controls |
|------|----------|
| `frontend/analysis_options.yaml` | Dart/Flutter lint rules |
| `backend/build.gradle.kts` | JaCoCo, Checkstyle, SpotBugs config |
| `backend/config/checkstyle/checkstyle.xml` | Java code style rules |
| `backend/config/spotbugs/exclude.xml` | SpotBugs exclusions |
| `quality-gates.sh` | Master quality gate script (this skill's implementation) |
| `.git/hooks/pre-push` | Git hook (invokes quality-gates.sh) |

## Thresholds
| Metric | Minimum | Action if Below |
|--------|---------|-----------------|
| Flutter test coverage | 70% | FAIL |
| Backend test coverage (JaCoCo) | 70% | FAIL |
| Flutter analyze errors | 0 | FAIL |
| Flutter analyze warnings | 0 | FAIL |
| File length | ≤500 lines | FAIL |
| Method length | ≤80 lines | FAIL |
| Cyclomatic complexity | ≤15 | FAIL |
| Duplicated blocks | ≤5 | FAIL |
| TODO/FIXME/HACK comments | 0 | FAIL |
| Known vulnerabilities (CVE) | 0 | FAIL |

## Agent Instructions
When running quality gates as an AI agent:
1. Execute `./quality-gates.sh` from repo root
2. If any gate fails, fix the issue before proceeding
3. Re-run until all gates pass
4. Maximum 5 fix iterations before escalating to human
5. Document any patterns discovered in `AI_CONTEXT.md`
6. Never mask a failure — if a test fails, report it as FAIL, not as a warning
