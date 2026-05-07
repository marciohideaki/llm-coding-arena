# lib_source/

Vendored snapshot of the LangChain.ex hex package source. Used **read-only** by the auditor
(`scripts/benchmark/auditor.py`) as ground truth when grep-verifying the judge's
`api_claims`. Without this directory, the verifier can only check the candidate's project
for symbol presence, not whether those symbols actually exist in LangChain.ex.

## Pinned version

The version pin lives in `VERSION` (one line, e.g. `0.3.3`). Bump it intentionally — the
auditor's results before and after a bump are not directly comparable since the API
surface may have changed.

When you bump:

1. Update `lib_source/VERSION`.
2. Run `./scripts/fetch_lib_source.sh` to re-fetch.
3. Bump `SCHEMA_VERSION` in `scripts/benchmark/auditor.py`.
4. Bump `schema_version` in `config/auditor.json`.
5. Re-run `scripts/run_audit.py --all --re-audit` so existing runs get re-scored.

## Why this directory is gitignored

The vendored content is ~hundreds of KB of published package source we don't own. Anyone running the
auditor must re-fetch via `./scripts/fetch_lib_source.sh`. This keeps our repo lean and
avoids confusion about which version is "current".

## Layout after fetch

```
lib_source/
├── VERSION                   # the pin
└── langchain-<version>/      # produced by fetch_lib_source.sh
    ├── lib/                  # the .ex source the verifier greps
    ├── mix.exs               # for cross-checking declared API surface
    ├── README.md             # package README
    └── LICENSE               # package license
```

## Updating the canonical / hallucination symbol lists

If a LangChain.ex bump adds new public functions or removes existing ones:

1. Update `config/auditor.json` → `canonical_symbols` and `hallucination_symbols`.
2. Update `docs/audit_prompt_template.md` and `prompts/audit_prompt.txt` so the judge knows the new ground truth.
3. Bump `SCHEMA_VERSION`.
