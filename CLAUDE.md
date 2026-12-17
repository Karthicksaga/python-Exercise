# Workspace

The active project is `godot-chennai/` (the Madras 24/7 game), on `master` (handoff: `godot-chennai/docs/handoff_cloud.md`). `chennai-open-world/` is paused: don't read, run or change it unless the owner asks. The Hop folders are not part of the game work.

- `hop-mobile-platform/`: Rider and Captain mobile apps (Capacitor + Vite + TypeScript). Read `hop-mobile-platform/CLAUDE.md` before changing anything there.
- `chennai-open-world/`: paused (see above).
- `godot-chennai/`: the Godot 4 version of the Chennai game, in active development. Read `godot-chennai/AGENTS.md` and the top of `godot-chennai/CONTINUE_MADRAS247.md` first; it uses the Godot skills in `.claude/skills/godot-*` (sources in `.claude/skills/GODOT_SKILLS_SOURCES.md`).
- `hop-platform/`: the Go API (`backend/`), plus the canonical mobile UI renderer in `prototypes/mobile-first/` that both mobile apps import. Read `hop-platform/CLAUDE.md` for backend work.

UI work on either app also needs the skill `.agents/skills/hop-mobile-design/SKILL.md`. Screenshot reviews, "make it fit" and redesign requests also use `.agents/skills/hop-design-review/SKILL.md` (layout rules plus `npm run test:audit`). Both are linked from `.claude/skills/` so they show up as `/hop-mobile-design` and `/hop-design-review`.

Suggestions (reviews, proposals, architecture ideas, issues found but not fixed) always go in `suggestions/`: one dated file each, plus a row in `suggestions/README.md`. Things that are built are documented in the project docs instead.

## Saving tokens
- Large files: `prototypes/mobile-first/app.js` (~150 KB), `style.css` (~3.3k lines) and `shared/design/animations.css` (~1.5k lines). Grep for the selector or function first, then read only that range.
- `node_modules/`, `dist/`, `test-results/`, `playwright-report/`, `evidence/` and `docs/ui-ux-audit-evidence/` are generated output. Never read them.
- API contract summary: `hop-platform/docs/API.md`. Read it instead of the Go handlers when you only need request/response shapes.
- Git: `master` is the main branch. Commit only when asked.
