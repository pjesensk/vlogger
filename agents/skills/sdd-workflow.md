---
name: sdd-workflow
description: Spec Driven Development workflow for automotive V-Model features
trigger: When implementing any new feature, module, or significant change
version: 1.0
---

# Skill: Spec Driven Development (SDD) Workflow

## Purpose
This skill enforces the four-phase SDD workflow aligned with the automotive V-Model.
Every feature must flow through Specify → Plan → Tasks → Implement & Test.

## Procedure

### Phase 1: Specify (`spec.md`)
1. Create a `spec.md` in the feature/module directory
2. Include:
   - **Feature Name**: Clear, descriptive title
   - **Objective**: What problem this solves
   - **Functional Requirements**: Numbered list (FR-001, FR-002, ...)
   - **Non-Functional Requirements**: Performance, safety, timing constraints
   - **Acceptance Criteria**: Measurable conditions for "done"
   - **Safety Classification**: ASIL level if applicable (QM, A, B, C, D)
   - **Traceability**: Link to parent requirement or SysML v2 element
3. Submit for human review before proceeding

### Phase 2: Plan (`plan.md`)
1. Create a `plan.md` in the same directory
2. Include:
   - **Architecture Decision**: Which patterns/frameworks to use
   - **Component Design**: Modules, interfaces, data flow
   - **Dependencies**: External libraries, other modules, MCP servers
   - **Integration Points**: How this connects to existing system
   - **Verification Approach**: Unit test strategy, integration test plan
   - **Risk Mitigation**: Safety considerations, fallback strategies
3. Submit for human review before proceeding

### Phase 3: Tasks (`tasks.md`)
1. Create a `tasks.md` in the same directory
2. Break down into granular, independently testable items:
   ```
   - [ ] Task 1: [description] — Verifies: FR-001
   - [ ] Task 2: [description] — Verifies: FR-002
   ```
3. Each task should be completable in a single focused session
4. Each task must reference which requirement it satisfies
5. Submit for human review before proceeding

### Phase 4: Implement & Test
1. Execute tasks sequentially
2. For each task:
   - Write implementation code
   - Write corresponding unit test
   - Run tests and confirm pass
   - Update `tasks.md` checkbox
3. After all tasks complete:
   - Run full test suite
   - Update `AI_CONTEXT.md` with discoveries
   - Submit for final human review

## V-Model Traceability
```
Requirements (spec.md) ←→ System Tests
Architecture (plan.md) ←→ Integration Tests
Detailed Design (tasks) ←→ Unit Tests
Implementation (code)   ←→ Code Review
```
