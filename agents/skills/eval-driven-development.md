---
name: eval-driven-development
description: Eval-Driven Development (EDD) for non-deterministic AI-generated code
trigger: When setting up test harnesses or validating AI-generated implementations
version: 1.0
---

# Skill: Eval-Driven Development (EDD)

## Purpose
Because generative AI is fundamentally non-deterministic, traditional "write code then test"
approaches are insufficient. EDD inverts this: define evaluation criteria FIRST, then let the
agent iterate until compliance is achieved.

## Core Principle
> Write the automated evaluation parameters (the rigorous boundaries of success) FIRST.
> Then set the agent loose in a loop where it modifies code, runs against the evaluation
> harness, catches its own errors, and iterates until 100% compliance.

## Procedure

### Step 1: Define the Eval Harness
Before any implementation, create the evaluation criteria:
1. **Functional Evals**: Input/output pairs that must pass (derived from spec.md)
2. **Structural Evals**: Code patterns that must/must-not exist (no recursion, etc.)
3. **Performance Evals**: Timing bounds, memory limits, throughput requirements
4. **Safety Evals**: Fault injection scenarios, boundary conditions

### Step 2: Write Test Fixtures First
```
tests/
```

### Step 3: Self-Healing Implementation Loop
The agent follows this cycle:
1. Generate/modify implementation code
2. Run eval harness: `flutter test` or `gradlew test`
3. If ALL evals pass → submit for human review
4. If any eval fails → analyze failure, modify code, go to step 2
5. Maximum 5 iterations before escalating to human

### Step 4: Statistical Compliance (for non-deterministic outputs)
For components where outputs may vary across runs:
- Run eval harness N times (minimum 10)
- All runs must pass (100% compliance threshold)
- Log any flaky results for investigation

## Integration with SDD
- Eval criteria are derived directly from `spec.md` acceptance criteria
- Each eval maps to a specific requirement (traceability)
- Eval results are recorded in `tasks.md` as verification evidence

## Anti-Patterns to Avoid
- ❌ Writing implementation before eval harness
- ❌ Weakening eval criteria to make tests pass
- ❌ Skipping performance/safety evals for "simple" changes
- ❌ Infinite retry loops without human escalation
