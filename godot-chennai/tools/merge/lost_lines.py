"""Finds code a merge silently dropped.

For each merge on a first-parent line, it lists the code lines one side added (against the merge
base) that the merge result no longer contains, and whether they are still missing at a target
(a commit, or WORKTREE for the files on disk). A merge that resolves a conflict by taking one side
leaves exactly this trace: the file parses, the tests that would notice may never have been run,
and a feature is quietly gone (the transit and culture layers, the Metro rules and the GET OUT pill
were all lost this way in Nov 2026).

Usage (from anywhere in the repository):
    python3 godot-chennai/tools/merge/lost_lines.py <from> <to> [target]
    python3 godot-chennai/tools/merge/lost_lines.py origin/feat/godot-chennai HEAD WORKTREE

Every hit needs a human look: a line an old branch added and a newer branch rewrote on purpose
(an English string that became a translation key, say) is reported too. Lines shorter than four
characters and comments are ignored.
"""
import difflib
import os
import subprocess
import sys

EXTS = (".gd", ".tscn", ".cfg", ".godot", ".gdshader", ".csv")
SCOPE = "godot-chennai"


def git(repo: str, *args: str) -> str:
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True,
                          encoding="utf-8", errors="replace").stdout


def show(repo: str, rev: str, path: str) -> list[str]:
    r = subprocess.run(["git", "-C", repo, "show", f"{rev}:{path}"], capture_output=True,
                       text=True, encoding="utf-8", errors="replace")
    return r.stdout.splitlines() if r.returncode == 0 else []


def added(a: list[str], b: list[str]) -> list[str]:
    out: list[str] = []
    for op, _i1, _i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if op in ("insert", "replace"):
            out += [l for l in b[j1:j2] if len(l.strip()) > 3 and not l.strip().startswith("#")]
    return out


def current(repo: str, target: str, path: str) -> set[str]:
    if target == "WORKTREE":
        try:
            with open(os.path.join(repo, path), encoding="utf-8") as fh:
                return set(l.strip() for l in fh.read().splitlines())
        except FileNotFoundError:
            return set()
    return set(l.strip() for l in show(repo, target, path))


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    frm, to = sys.argv[1], sys.argv[2]
    target = sys.argv[3] if len(sys.argv) > 3 else "HEAD"
    repo = git(os.path.dirname(os.path.abspath(__file__)), "rev-parse", "--show-toplevel").strip()
    lost_total = 0
    for m in git(repo, "rev-list", "--merges", "--first-parent", f"{frm}..{to}").split():
        base = git(repo, "merge-base", f"{m}^1", f"{m}^2").strip()
        print(git(repo, "log", "-1", "--format=%h %s", m).strip()[:90])
        found = False
        for side in ("1", "2"):
            parent = f"{m}^{side}"
            for f in git(repo, "diff", "--name-only", base, parent, "--", SCOPE).split():
                if not f.endswith(EXTS):
                    continue
                lost = added(show(repo, base, f), show(repo, parent, f))
                result = set(l.strip() for l in show(repo, m, f))
                gone = [l for l in lost if l.strip() not in result]
                if not gone:
                    continue
                now = current(repo, target, f)
                still = [l for l in gone if l.strip() not in now]
                if not still:
                    continue
                found = True
                lost_total += len(still)
                print(f"    parent {side} {f}: {len(still)} line(s) still missing at {target}")
                for l in still[:8]:
                    print(f"        - {l.strip()[:120]}")
        if not found:
            print("    (nothing lost)")
        sys.stdout.flush()
    return 1 if lost_total else 0


if __name__ == "__main__":
    sys.exit(main())
