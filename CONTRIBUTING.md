# Contributing

`llm-coding-arena` is an evolving benchmark. The most valuable contributions are:

1. New judge models (with calibration data).
2. New target models in `config/models.json` (with `selection_reason`).
3. Calibration data — runs of known-tier models and the `audit.json` they produced.
4. Bug fixes in the runner / verifier / runtime validator.
5. Documentation improvements (both EN and PT-BR — both must be updated).

## Development Setup

```bash
git clone https://github.com/marciohideaki/llm-coding-arena.git
cd llm-coding-arena

# Vendor the LangChain.ex source (required for the verifier)
./scripts/fetch_lib_source.sh

# Install the only Python dep (auditor judge)
pip install --user anthropic

# Verify
python3 -m compileall -q scripts/
python3 -c "
import sys; sys.path.insert(0, 'scripts')
from benchmark.config import BenchmarkConfig
from benchmark.auditor import AuditConfig
from pathlib import Path
print('OK', len(BenchmarkConfig.load(Path('config/models.json')).models), 'models')
"
```

## Adding Features

1. Fork the repository and create a feature branch:
   ```bash
   git checkout -b feat/your-feature
   ```
2. Make focused changes — one PR per feature.
3. If you change documentation, **update both `docs/en/` and `docs/pt-br/`**. PRs that update only one language will be asked to mirror.
4. If you change the rubric in `config/auditor.json` or the audit prompt, **bump `auditor.SCHEMA_VERSION`** in `scripts/benchmark/auditor.py` and add a CHANGELOG entry.
5. If you bump the LangChain.ex pin in `lib_source/VERSION`, document it in CHANGELOG with a brief note on what changed in the API surface.
6. Verify all CLIs still parse:
   ```bash
   python3 scripts/run_benchmark.py --help
   python3 scripts/run_audit.py --help
   python3 scripts/analyze_results_runtime.py --help
   ```
7. Open a pull request with a clear description.

## Adding a New Judge Model

PRs adding a judge to `config/auditor.json` `judge_models[]` should include:

- The judge entry itself (model id, provider, pricing approximation).
- An adapter function in `auditor.py` modeled after `call_judge_anthropic()` (only if a new provider is needed).
- Calibration data: the `audit.json` outputs from running this judge against 3 local reference models (one each at Tier A, B, C) so we can verify the judge's reliability.

## Adding a New Target Model

PRs adding a model to `config/models.json` should include:

- The model entry with all fields populated, especially `selection_reason` (one paragraph explaining why this model is worth a slot).
- Verification that the runner type (`opencode`, `codex`, or `claude`) is correctly set.
- A note in the PR description on whether `enable_followup` should be true or false (and why).

## Commit Style

- Present tense, imperative mood: "add feature" not "added feature".
- Prefix with type when applicable: `feat:`, `fix:`, `docs:`, `refactor:`, `test:`.
- Reference issues when relevant: `feat(auditor): add openai judge — closes #42`.
- No AI attribution lines in commits — those belong in PR descriptions if needed.

## Pull Request Checklist

- [ ] Tests / smoke checks pass (`python3 -m compileall -q scripts/`).
- [ ] Both `docs/en/` and `docs/pt-br/` updated when documentation changes.
- [ ] CHANGELOG entry added under `[Unreleased]`.
- [ ] Schema bumps documented if applicable.
- [ ] No secrets or API keys in commits (check `.env`, log files, generated `result.json`).
- [ ] Pre-commit run if you have hooks installed.

## Code of Conduct

Be kind, be constructive, be inclusive. Disagreement on technical choices is welcome; personal attacks are not. We follow the [Contributor Covenant](https://www.contributor-covenant.org/) implicitly — if a situation arises that needs explicit handling, we'll add the formal version.

## License

By contributing, you agree your contributions will be licensed under the same MIT License as the rest of the project. See [LICENSE](LICENSE).
