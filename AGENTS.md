# Rain 0.0.6 · Blood 0.0.25

## Runtime features

Run `rain features` first. New apps store `[]` in `rain.features` for SQLite only. A missing file selects the full runtime. Imports and environment variables never enable code.

`rain new studio --postgres --images` records `["--postgres","--images"]`. SQLite stays available. `--storage` adds uploads and search. Both `--s3` and `--images` imply storage.

`rain features set --postgres --images` replaces **all** flags. Bare `rain features set` resets to SQLite only. Preserve deployed providers and workers. Use the command on a clean scaffold. Commit the config, manifest, lock and regenerated sources together. Review deployment settings, migrate the intended database with approval, then run `rain verify`.

## Agent commands

Check `rain version` for compiler identity and capabilities. Use `rain context route ID --implementation` for source evidence. Append `--tests` for compiler-selected tests without executing them. MCP `rain_plan` and `rain_try` accept an `ops` array. Successful tries persist. Run `rain_verify` with `plan` set to true for a preview. Review slice obligations before handoff.

Start with `rain context` or connect via `rain mcp`. Search names and public paths with `rain context find TEXT`. Use `rain help COMMAND` for exact syntax. Read the relevant section of [.agents/skills/rain/SKILL.md](.agents/skills/rain/SKILL.md).

Keep app code in namespace app. Standard layout puts Rain-owned generated files under `gen/` (never hand-edit), vertical slices under `slices/<op>.blood`, templates under `views/*.rain`, and app tests under `tests/*_tests.blood`. Keep plain CRUD local. In web apps prefer `rain try` / `rain intent` with `add_slice` for co-located vertical slices (`slices/<op>.blood`), declare `needs { Authorized }` on sensitive helpers, and verify routes in memory with `rain probe` and `rain audit`. Keep credentials, sessions, grants and database URLs private.

Iterate fast with `rain test --affected --brief --detail` and `rain verify --fix --detail`. Run full `rain verify` in a trusted checkout before handoff. Check exit codes and report any checks skipped.
