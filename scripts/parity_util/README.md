# parity_util

Manual parity comparison CLI for `dart_apitool`. Runs `dart_apitool diff` (and optionally `extract`) on real-world packages for both a baseline version and the current checkout, then reports any differences with full declaration context paths.

Intended for local regression checks on larger refactors or releases (not run in CI).

## Setup

```bash
cd scripts/parity_util
dart pub get
```

## Usage

Run from the repository root or `scripts/parity_util/`:

```bash
# Compare current working tree against `main` on the 10 popular pub.dev packages
dart run scripts/parity_util/bin/parity_util.dart compare --baseline main

# Compare against a release tag on both popular and dart-lang/ecosystem suites
dart run scripts/parity_util/bin/parity_util.dart compare \
  --baseline v0.23.2 \
  --suite all

# Run a focused subset and include `extract` comparison
dart run scripts/parity_util/bin/parity_util.dart compare \
  --baseline upstream/main \
  --targets http,riverpod \
  --extract

# Save report to a file and exit non-zero on differences
dart run scripts/parity_util/bin/parity_util.dart compare \
  --baseline upstream/main \
  --report-file /tmp/parity_report.txt \
  --fail-on-diff
```

## Caching

Baseline git worktrees, baseline JSON outputs, and the shallow `dart-lang/ecosystem` clone are cached under `<repo>/.dart_tool/parity_cache` (configurable via `--cache-dir`) so re-runs only execute the candidate checkout. Pass `--refresh-baseline` to force re-running the baseline.

## Targets

Targets are configured in [`targets.json`](targets.json) under `suites`:
- `popular`: 10 popular pub.dev package version pairs
- `ecosystem`: `firehose`, `dart_flutter_team_lints`, and `firehose` test_data fixtures
- `extended`: 27 further version pairs across 22 popular packages (several packages with multiple pairs, including major version bumps), focused on generics- and inheritance-heavy APIs
