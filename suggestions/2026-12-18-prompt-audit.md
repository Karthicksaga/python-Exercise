# Prompt audit, 18 Dec 2026

Applied on 18 Dec 2026: hunks 1-8 (findings 1-7) and the removal of the two stub skill files. Findings 8 and 9 and the low-confidence items are left for the owner.

## Scope and assumptions

- **Target model:** Claude Sonnet 5.5, the model running this audit. The subagents pin `opus`, `sonnet` and
  `haiku`; no finding depends on the difference.
- **Project root:** `D:/python-Exercise`.
- **Read in full:** `CLAUDE.md`, `godot-chennai/AGENTS.md`, `hop-platform/CLAUDE.md`,
  `hop-mobile-platform/CLAUDE.md` and `AGENTS.md`, `chennai-open-world/AGENTS.md`, the three files in
  `.claude/agents/`, `.claude/skills/chennai-game-design/SKILL.md`.
- **Searched for dated patterns, not read line by line:** the other skills in `.claude/skills/` (about 840 KB,
  a third-party game pack) and the skills synced from your account in `~/.claude/skills/synced/`.
- **Not found:** `CLAUDE.local.md`, `.claude/CLAUDE.md`, `~/.claude/CLAUDE.md`, user rules, commands, agents and
  output styles, a managed-policy file, ancestor files, plugin skills.
- **Not audited:** memory files (outside the list you gave), `~/.claude/skills/.trash/` (does not load), paths
  named inside `chennai-open-world/AGENTS.md` (the folder is paused).
- **No git history:** `.git/config` sets `extensions.worktreeconfig`. Which of two conflicting passages is newer
  was judged from the content and the code.
- One project-wide search for the missing skill names stopped at its time limit, so that reference list may be
  incomplete.
- .env files, credential files, private keys, and a coding agent's settings and MCP files are outside this audit,
  so a prompt or model ID kept in one may not have been checked.

## Summary

The dated wording is minimal. The problems are facts the repository has outgrown, and these slow a new session
the most:

1. Two Hop skills that `CLAUDE.md` tells agents to use do not exist.
2. The reading order points at old handoffs, an 8 Dec work queue and a branch that is no longer the base.
3. The subagents still require a full test run that the current handoff rules out.

Counts: Group 1 (dated text) 1 flag. Group 2 (stale or conflicting) 9. Group 3 (tool descriptions) not
applicable. Group 4 (request code) not applicable; the three subagents are not redundant.

This audit did not run your code or prompts, so it has not measured what any change does on your project. Test
each change before you rely on it.

## Findings

### High confidence

**1. Missing skills.** `CLAUDE.md:10`, `hop-mobile-platform/CLAUDE.md:119`
- Evidence: "UI work on either app also needs the skill `.agents/skills/hop-mobile-design/SKILL.md`."
- Pattern: Volatile specifics. There is no `.agents` folder. `.claude/skills/hop-mobile-design` and
  `hop-design-review` are 38-byte text files holding a path into it (links checked out as plain files).
- Action: remove the references, or restore the skills if you have them elsewhere (then skip hunks 1 and 3).
  If removing, also delete the two stub files. `hop-mobile-platform/README.md` and
  `tests/design-audit.spec.mjs` mention the names too.

**2. Old handoff pointer.** `CLAUDE.md:7`
- Evidence: "Read `godot-chennai/AGENTS.md` and the top of `godot-chennai/CONTINUE_MADRAS247.md` first"
- Pattern: Instructions that contradict each other. Line 3 names `docs/handoff_cloud.md`; the top of that file
  sends readers to a 7 Dec handoff.
- Action: rewrite.

**3. Reading order.** `godot-chennai/AGENTS.md:3-5`
- Evidence: "Read this, then `docs/handoff.md` (who did what last, what is next), `docs/progress.md`,
  `docs/technical-decisions.md` (G-n) and `MIGRATION_PROMPT.md` (the brief) before changing anything."
- Pattern: Instructions that contradict each other (`CLAUDE.md:3`). Those files are also very large:
  `technical-decisions.md` is about 690 KB and `handoff.md` about 340 KB.
- Action: rewrite.

**4. Expired work queue.** `godot-chennai/AGENTS.md:53-57`
- Evidence: "Queue on 8 Dec, after the running jobs (arm posture, theft door, ...)"
- Pattern: Time-sensitive content. Today's list is in `handoff_cloud.md`.
- Action: rewrite, keeping the 1 January release line.

**5. Old base branch.** `godot-chennai/AGENTS.md:95`
- Evidence: "Branch `agent/godot-<topic>` from `feat/godot-chennai`"
- Pattern: Instructions that contradict each other. `CLAUDE.md:3` says work is on `master`.
- Action: rewrite.

**6. A button that does not exist.** `.claude/skills/chennai-game-design/SKILL.md:55`
- Evidence: "HIJACK by stopped traffic"
- Pattern: Volatile specifics. `assets/i18n/en.csv` has `TAKE OVER` and no `HIJACK`.
- Action: rewrite.

**7. Two descriptions of the OpenStreetMap view.** `hop-mobile-platform/CLAUDE.md:21`
- Evidence: "drawn by MapLibre under Leaflet, so pins, routes and vehicles stay Leaflet markers"
- Pattern: Instructions that contradict each other. Lines 194-195 say MapLibre is used directly with Leaflet as
  the fallback, and `shared/maps/PrototypeMap.ts:830` agrees.
- Action: rewrite. Line 23 also has two bullets run together.

### Needs your decision (no edit proposed)

**8. Full test run.** `.claude/agents/godot-complex.md:22-24`, `godot-standard.md:24-26`
- Evidence: "Before reporting: `./run_tests.sh` (0 broken, all pass) ... CI green on your branch."
- Conflicts with `handoff_cloud.md`: "Test only what you change ... No full suite unless the owner asks". Also,
  `sync_from_threejs.py --check` was recorded as failing on 13 Dec, so agents cannot meet this line.
- Flagged because the fix loosens a check. Suggested: "Before reporting: `./run_tests.sh --filter=<name>` for
  what you changed; run the full suite only if asked."

**9. Pushing.** `godot-chennai/AGENTS.md:95-96` against `CLAUDE.md:18`
- "push at every milestone" against "Commit only when asked". Agent files also say "never push to
  `feat/godot-chennai`" and do not name `master` (`godot-complex.md:17`, `godot-standard.md:17`,
  `godot-light.md:16`).
- Suggested: agents commit and push their own `agent/godot-*` branch; never push `master` unless you ask.

### Low confidence (no edit proposed)

- `.claude/skills/`: about 90 skills load their descriptions into every session, many for engines this project
  does not use (Unity, Unreal, Roblox, Bevy, Phaser and others). This session's skill list was already being
  shortened to fit. Keeping only the Godot and general game skills would help; that is your call.
- `chennai-game-design/SKILL.md:92`: screenshots "under xvfb" works on a Linux cloud machine, not on your
  Windows PC.
- `hop-mobile-platform/CLAUDE.md:110-217`: dated "phone-test fixes" sections read as a change log. The facts in
  them are useful; moving the history to `docs/` would shorten the file.
- `hop-platform/CLAUDE.md:14-24`: the backend map does not list the newly merged `circle.go` and
  `feature_flags.go`.
- Synced account skills: no findings proposed; local edits there would be overwritten by the sync.

## Proposed diff

Hunk 1, finding 1:

```diff
--- a/CLAUDE.md
-UI work on either app also needs the skill `.agents/skills/hop-mobile-design/SKILL.md`. Screenshot reviews, "make it fit" and redesign requests also use `.agents/skills/hop-design-review/SKILL.md` (layout rules plus `npm run test:audit`). Both are linked from `.claude/skills/` so they show up as `/hop-mobile-design` and `/hop-design-review`.
+Screenshot reviews, "make it fit" and redesign requests on either app also run `npm run test:audit` in `hop-mobile-platform/`.
```

Hunk 2, finding 2:

```diff
--- a/CLAUDE.md
-Read `godot-chennai/AGENTS.md` and the top of `godot-chennai/CONTINUE_MADRAS247.md` first; it uses
+Read `godot-chennai/AGENTS.md` first; it uses
```

Hunk 3, finding 1:

```diff
--- a/hop-mobile-platform/CLAUDE.md
-... on phone sizes, with screenshots in the report. Review workflow: `.agents/skills/hop-design-review/SKILL.md`.
+... on phone sizes, with screenshots in the report.
```

Hunk 4, finding 3:

```diff
--- a/godot-chennai/AGENTS.md
-Read this, then `docs/handoff.md` (who did what last, what is next), `docs/progress.md`,
-`docs/technical-decisions.md` (G-n) and `MIGRATION_PROMPT.md` (the brief) before changing
-anything. Update `docs/handoff.md` when you stop.
+Read this and `docs/handoff_cloud.md` (current state and open bugs) before changing anything.
+Then search `docs/handoff.md`, `docs/progress.md`, `docs/technical-decisions.md` (G-n) and
+`MIGRATION_PROMPT.md` (the brief) for the parts that touch your task; they are too large to
+read whole. Update `docs/handoff_cloud.md` when you stop.
```

Hunk 5, finding 4:

```diff
--- a/godot-chennai/AGENTS.md
-  and starts an agent on it without asking, with at most 5 running (7.8 GB RAM). Queue on 8 Dec, after the running
-  jobs (arm posture, theft door, police/siren/aiming, helicopter and police bikes, street fighters, shops and petrol):
-  1) combine with `master` (PR 19-23), test, build for the phone; first the roads work in `suggestions/2026-12-08-godot-road-guidelines-signs-trees.md`; 2) engaging tasks and the tea kadai hub;
-  3) phone load time and frame rate; 4) driving flicker; 5) car radio and loading screen; then interiors,
-  aeroplane, story, animals, voices. Release is announced for 1 January: keep the last week for testing and fixes.
+  and starts an agent on it without asking, with at most 5 running (7.8 GB RAM). The work list is in
+  `docs/handoff_cloud.md`. Release is announced for 1 January: keep the last week for testing and fixes.
```

Hunk 6, finding 5:

```diff
--- a/godot-chennai/AGENTS.md
-- Branch `agent/godot-<topic>` from `feat/godot-chennai`; push at every milestone
+- Branch `agent/godot-<topic>` from `master`; push at every milestone
```

Hunk 7, finding 6:

```diff
--- a/.claude/skills/chennai-game-design/SKILL.md
-- **Context, not clutter:** buttons appear when they apply (ENTER near a vehicle, HIJACK by stopped
+- **Context, not clutter:** buttons appear when they apply (ENTER near a vehicle, TAKE OVER by stopped
```

Hunk 8, finding 7:

```diff
--- a/hop-mobile-platform/CLAUDE.md
-- OpenStreetMap (approved Nov 2026): Hop's own vector style from OpenFreeMap tiles (`shared/maps/vectorStyle.ts`), drawn by MapLibre under Leaflet, so pins, routes and vehicles stay Leaflet markers and tests are unchanged.
+- OpenStreetMap (approved Nov 2026): Hop's own vector style from OpenFreeMap tiles (`shared/maps/vectorStyle.ts`), drawn by MapLibre (`shared/maps/maplibre.ts`); Leaflet (`osm.ts`) is the fallback. See "OpenStreetMap in 3D" below.
```

```diff
--- a/hop-mobile-platform/CLAUDE.md
-muted by a CSS filter.- Pins (`shared/maps/pins.ts`):
+muted by a CSS filter.
+- Pins (`shared/maps/pins.ts`):
```
