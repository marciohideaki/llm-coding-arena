## What

<!-- One-line description of what this PR does. -->

## Why

<!-- Why is this change needed? Link relevant issues. -->

## How

<!-- High-level approach. Anything that won't be obvious from the diff. -->

## Validation

- [ ] `python3 -m compileall -q scripts/` passes
- [ ] `python3 scripts/run_benchmark.py --help` succeeds
- [ ] `python3 scripts/run_audit.py --help` succeeds
- [ ] If config schemas changed: example loads via `BenchmarkConfig.load()` / `AuditConfig.load()`
- [ ] If rubric or audit prompt changed: `auditor.SCHEMA_VERSION` bumped
- [ ] If `lib_source/VERSION` bumped: re-fetch verified, CHANGELOG entry added
- [ ] Documentation updated in **both** `docs/en/` and `docs/pt-br/` if applicable
- [ ] CHANGELOG entry under `[Unreleased]`
- [ ] No secrets committed (no `.env`, no real API keys in fixtures)

## Calibration data (for new judges or models)

<!-- Paste links to audit.json outputs from at least 3 reference runs (Tier A / B / C). Skip if not applicable. -->
