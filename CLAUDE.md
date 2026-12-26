# CLAUDE.md

Read [AGENTS.md](AGENTS.md) first.

## Opus must approve every release (user rule)

- **No release without Opus's approval**: before creating or pushing a version tag, publishing to CurseForge or running
  the release workflow, a separate review agent on the Opus model (`model: "opus"`, read-only) reviews everything that
  has changed since the last release and says it is safe to release.
- "Do not release" means: fix the findings and ask Opus again. Any code change after its approval needs a new look.
- No second review for code Opus has only just seen (user rule, 2026-12-26): when its recent review covers the code
  being released, release on that; a version bump or changelog line does not count as a change.
- This does not replace the user's own request: release only when the user asks, and only after Opus agrees.
- If Opus cannot be run, do not release; tell the user.
