# Snapshots of uncommitted work in three other worktrees (29 Nov 2026)

These changes were never committed anywhere. They are kept here as patches so nothing is lost. **They are not
applied** to the game code: they come from older bases, and the branch has newer versions of many of these files,
so applying them blindly could undo later work.

| Patch | Worktree | Base commit |
|---|---|---|
| `night-nav-carjack.patch` | `D:/wt-night-nav-carjack` | see `.files.txt` |
| `vehicle-sound.patch` | `D:/wt-vehicle-sound` | see `.files.txt` |
| `godot-repairs.patch` | `C:/Users/karthick/Desktop/wt-godot-repairs` | see `.files.txt` |

Each patch holds only files whose content (or deletion) was not found in the branch history. To read one in full,
check out its base commit in a new temporary worktree and run `git apply` there. Compare file by file with the
branch and restore only features that are really missing, with a test for each. The original worktrees were not
changed.
