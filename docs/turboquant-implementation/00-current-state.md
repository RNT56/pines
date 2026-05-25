# Current State

This document records the observed local repository state at the start of the implementation-doc pass. It is intentionally factual and should be updated by W25 before implementation branches begin.

## Observed workspace

Root workspace:

```text
../mlx-forks
```

Related Pines repo:

```text
.
```

## Observed branches and commits

Updated during W25 Wave 0 reconciliation on 2026-05-25.

| Repo | Branch | Observed HEAD | Dirty state |
| --- | --- | --- | --- |
| `pines` | `codex/local-runtime-hardening` | `a198517b9a41634368b4af5bbb362941ec1eac6f` | clean in the W25 worker worktree |
| `mlx-swift` | `codex/turboquant-core-completion` | `3f794f368a6c4b39684487e00f91fcb38fd644c1` | clean in the W1 worker worktree |
| `mlx-swift-lm` | `codex/turboquant-completion-hardening` | `2f4e6de0f4a49babccf2171304b272253ac47293` | clean in the W4 worker worktree |

## Observed Pines pins

`pines/project.yml` currently pins:

| Package | Revision |
| --- | --- |
| `MLXSwift` | `c13bf4998f49a8b1772fbed79d94127e06610aae` |
| `MLXSwiftLM` | `dccd34bb96853069a3599ea7ffc9241575566a0e` |

The generated Xcode package resolution at
`Pines.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`
lists the same `MLXSwift` and `MLXSwiftLM` revisions as `project.yml`.

`pines/docs/TURBOQUANT.md` currently lists a different older pair:

| Package | Revision listed in `docs/TURBOQUANT.md` |
| --- | --- |
| `MLXSwift` | `2064810c5b9b11b5dfdaf1a94ebff940d18fa649` |
| `MLXSwiftLM` | `02d671a82dbe8d6591ace67f46705b7aa77209eb` |

This is documentation drift only in Wave 0. W25 records it; W0/INT-2A/INT-2B own any
compatibility-pair or pin-state promotion, and production pin movement must wait for
the later compatibility validation gates.

## Observed LM attention safety state

`mlx-swift-lm/Libraries/MLXLMCommon/AttentionUtils.swift` currently has:

- a throwing attention path;
- typed-ish TurboQuant attention errors;
- no obvious all-zero fallback in the inspected path;
- deprecated non-throwing wrappers that still call `fatalError` when failures cannot be represented semantically.

The P0 safety target remains:

1. no Pines-facing product call site uses non-throwing wrappers;
2. no product path can fatal on TurboQuant failure;
3. failure maps to typed runtime errors;
4. no product path returns zero or guessed tensors.

## Implemented Pines foundation

Pines already has a substantial local-first foundation:

- SwiftUI app shell;
- typed stream events;
- local/cloud execution routing rules;
- model catalog and preflight;
- persistence schema;
- vault chunking and vector index;
- local attachments and file staging;
- MLX runtime bridge;
- exact app-level pins to MLX forks;
- TurboQuant runtime diagnostics;
- memory/thermal adaptive profiles;
- memory-warning unload;
- foreground-only MLX execution;
- OSLog and MetricKit hooks;
- CI validation scripts;
- local-first security boundary with opt-in cloud and sync behavior.

## Known incomplete product gates

The following are not complete and remain release blockers for the long-context target:

- real-device TurboQuant acceptance on the A16-through-A19 Pro matrix;
- evidence-backed model/device/mode compatibility claims;
- detailed model compatibility UI;
- runtime admission before local generation;
- full memory-zone accounting;
- planned-vs-actual memory calibration;
- typed app-level TurboQuant failure mapping;
- complete run decision ledger;
- final privacy-manifest validation against the resolved package graph;
- encrypted KV snapshot persistence and restore.

## Immediate implementation blockers

P0 blockers:

1. Product-path fatal removal or product-path avoidance in `mlx-swift-lm`.
2. `TurboQuantStorageEstimate` or an explicitly declared replacement storage-estimate contract in `mlx-swift`.
3. Mode/fallback contract, including fallback-contract hashing.
4. Admission service.
5. RunDecision ledger.
6. Runtime bridge integration.
7. Compatibility-pair validation and pin/document synchronization.

## Current-state update procedure

Before any implementation branch begins:

1. Run `git status --short` in all three repos.
2. Record HEAD SHAs.
3. Record package pins.
4. Record whether `docs/TURBOQUANT.md`, `project.yml`, and `Package.resolved` agree.
5. Record whether product-path fatal and zero-output blockers still exist.
6. Update `compatibility-pair.json` to `pending`.
7. Do not promote any pair to `green` until the validation commands in [Validation and Release Gates](12-validation-and-release-gates.md) pass.
