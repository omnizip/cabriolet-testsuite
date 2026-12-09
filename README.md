# cabriolet-testsuite

Language-neutral conformance tests for cabriolet implementations: the
**same fixture bytes, the same YAML cases, the same expectations** for the
Ruby gem, the Rust port (cabriolet-rs), and any Python or TypeScript/WASM
implementation. Modeled on `pubid/pubid-testsuite`.

## Layout

- `reference-docs/cab/fixtures/*.cab` — ground-truth archives, byte-identical
  to the reference corpus (provenance in `reference-docs/cab/README.md`).
- `tests/cab/*.yaml` — generated cases. One file per fixture; each case is
  `list` (entry names, sizes) or `extract` (decoded file names + content
  SHA-256), or a negative case with a neutral error enum.
- `schema/testcase.schema.yaml` — the case schema (JSON-Schema subset).
- `tools/generate.rb` — regenerates `tests/` and `reference-docs/` from the
  sibling cabriolet checkout (`CABRIOLET_GEM_DIR`, default `../cabriolet`).
- `coverage-matrix.json` — fixture × operation coverage, reconciled by
  `tools/validate.rb`.

## Case contract

Every case carries:

- `id` — `cab.<fixture>.<operation>.<NNNN>`.
- `fixture` — file name under `reference-docs/cab/fixtures/`.
- `fixture_sha256` — SHA-256 of the fixture bytes; an implementation MUST
  verify this before testing (guards against modified corpora).
- `operation` — `list` or `extract`.
- `expect.entries` (list) — one row per entry: `path` (UTF-8 rendering),
  `path_sha256` (SHA-256 of the raw path bytes, for byte-exact name checks),
  `size` (uncompressed size).
- `expect.files` (extract) — one row per extracted file: `path`,
  `path_sha256`, `size`, `sha256` (content hash).
- `expect.error` (negative cases) — a neutral enum value: `invalid_signature`,
  `unsupported_method`, `corrupt_data`, `checksum_mismatch`, `io_error`.

Language independence rules:

1. No implementation class names in cases; errors use the neutral enum, and
   each implementation maps its native exceptions onto it.
2. `path` is the UTF-8 rendering of the entry name; the byte-exact check is
   `path_sha256` (computed over the raw name bytes the reference produces).
3. Expected extraction output is the reference implementation's own result —
   names and bytes, no hand-normalization.
4. MECE: each fixture contributes exactly one `list` case and, where the
   reference extracts it, exactly one `extract` case. Fixtures the reference
   cannot extract are recorded in the matrix as `debt`, never dropped.

## Consuming the suite

An implementation runner reads `tests/cab/*.yaml`, verifies
`fixture_sha256`, performs the operation, and asserts each row. Partial
conformance (e.g. a port that has not implemented Quantum yet) is reported
per case, never hidden: the Rust runner in `cabriolet-rs` consumes this
corpus directly.

## Regeneration

```sh
CABRIOLET_GEM_DIR=../cabriolet ruby tools/generate.rb
ruby tools/validate.rb   # byte-identity + MECE reconciliation
```

Regeneration is deterministic; diffs are reviewed in PRs. Never edit
`tests/` by hand.
