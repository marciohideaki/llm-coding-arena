---
name: Bug report
about: Report a defect in the harness, auditor, or runtime validator
title: '[BUG] '
labels: bug
assignees: ''
---

**Describe the bug**
A clear and concise description of what the bug is.

**To Reproduce**
Steps to reproduce:
1. Command run: `python3 scripts/run_... --model ...`
2. Expected: ...
3. Actual: ...

**Relevant logs**
- `results/<slug>/result.json` (paste the relevant fields, redact API keys)
- `results/<slug>/audit.json` if applicable
- `results/<slug>/runtime/*.log` if applicable
- Console output of the failing command

**Environment**
- OS: [e.g. Ubuntu 24.04]
- Python: [`python3 --version`]
- opencode / codex / claude version: [versions]
- llm-coding-arena commit: [`git rev-parse HEAD`]

**Additional context**
Did you bump `lib_source/VERSION` recently? Any non-default judge or rubric weights?
