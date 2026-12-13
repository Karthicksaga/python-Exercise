"""Authors the pull clips (author_carjack.author) and judges them on the game's recorded thefts
(pull_game_replay). Command-line Blender only:

    blender -b --python tools/blender/pull_replay_run.py -- <out dir> [--save-base=<npz>] \
        [--replay=<dump dir>] [--base=<npz>] [--vehicles=a,b] [--sheet]

--save-base: write the clips as authored now (the clip a dump was recorded with).
--replay: the count of every dump in the folder, the clip changed from --base to the one authored now
(without --base: the game's own frames, which must give the game's numbers).
--sheet: the worst frame of each vehicle's first steal, from the door side and from above.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# CJ_SRC: author the clips from another copy of author_carjack.py (an older clip, for --save-base).
if os.environ.get("CJ_SRC"):
    sys.path.insert(0, os.environ["CJ_SRC"])
import author_carjack as cj  # noqa: E402
import pull_game_replay as pr  # noqa: E402


def arg(name, default=None):
    for a in sys.argv:
        if a.startswith("--%s=" % name):
            return a.split("=", 1)[1]
    return default


def overrides():
    """CJ_SET="NAME=value,NAME=value": author_carjack constants for a quick try (not for a bake)."""
    for kv in filter(None, os.environ.get("CJ_SET", "").split(",")):
        k, v = kv.split("=")
        if k == "POLE":
            pr.POLE[0] = tuple(float(x) for x in v.split("/"))
        elif k == "SHIFT":
            pr.SHIFT[0] = float(v)
        elif k == "SHIFT_BY":
            pr.SHIFT_BY.update({a.split(":")[0]: float(a.split(":")[1]) for a in v.split("/")})
        elif k == "UPPER_K":
            pr.UPPER_K[1] = float(v)
        else:
            setattr(cj, k, float(v))
        print("SET", k, v)


def sweep(clips, tgt, body):
    """CJ_SWEEP="A=1|2;B=3|4": every combination authored and replayed (--replay, --base, --vehicles);
    one SWEEP line each with the driver and player totals."""
    import itertools
    import io
    import contextlib
    axes = [(kv.split("=")[0], [float(x) for x in kv.split("=")[1].split("|")]) for kv in os.environ["CJ_SWEEP"].split(";")]
    base, _ = pr.load_base(arg("base"))
    names = arg("vehicles").split(",") if arg("vehicles") else None
    for combo in itertools.product(*[v for _, v in axes]):
        for (k, _), v in zip(axes, combo):
            if k == "SHIFT":
                pr.SHIFT[0] = v
            elif k == "UPPER_K":
                pr.UPPER_K[1] = v
            elif k.startswith("POLE_"):
                p = list(pr.POLE[0])
                p[("POLE_OUT", "POLE_DOWN", "POLE_BACK").index(k)] = v
                pr.POLE[0] = tuple(p)
            else:
                setattr(cj, k, v)
        cj.CHECK.clear()
        cj.PATHS.clear()
        with contextlib.redirect_stdout(io.StringIO()):
            cj.author(clips, tgt, body)
        arrays, hh = pr.clip_arrays(cj.CHECK, tgt)
        rows = pr.replay(arg("replay"), base, arrays, hh, names)
        td = sum(r["steals"][0]["res"]["driver"]["frames"] for r in rows.values())
        tp = sum(r["steals"][0]["res"]["player"]["frames"] for r in rows.values())
        per = " ".join("%s:%d/%d" % (v, r["steals"][0]["res"]["driver"]["frames"], r["steals"][0]["res"]["player"]["frames"]) for v, r in rows.items())
        el = max(r["steals"][0]["elbow"] for r in rows.values())
        print("SWEEP %s driver %d player %d elbow %+.1f | %s" % (" ".join("%s=%g" % (k, v) for (k, _), v in zip(axes, combo)), td, tp, el * 100, per), flush=True)


def main():
    import bake_mixamo_moves as bm
    overrides()
    out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
    os.makedirs(out_dir, exist_ok=True)
    rig, body, _, tgt, clips = bm.prepare(only={"idle", "car_pulled_l", "car_pulled_r"})
    if os.environ.get("CJ_SWEEP"):
        sweep(clips, tgt, body)
        return
    cj.author(clips, tgt, body)
    arrays, hh = pr.clip_arrays(cj.CHECK, tgt)
    if arg("save-base"):
        pr.save_base(arg("save-base"), arrays, hh)
        print("BASE saved", arg("save-base"))
    if arg("replay"):
        base = None
        if arg("base"):
            base, _ = pr.load_base(arg("base"))
        names = arg("vehicles").split(",") if arg("vehicles") else None
        rows = pr.replay(arg("replay"), base, arrays if base is not None else None, hh, names)
        summary = {}
        tot = {"driver": 0, "player": 0, "game_driver": 0, "game_player": 0}
        for vid, r in rows.items():
            first = r["steals"][0]
            res, elbow = first["res"], first["elbow"]
            g = r["game"]
            gd = pr.frames_of(g.get("f8_driver_clear", {}).get("v", ""))
            gp = pr.frames_of(g.get("f9_player_clear", {}).get("v", ""))
            ge = g.get("f13_hands", {}).get("v", "")
            second = ""
            if len(r["steals"]) > 1:
                s2 = r["steals"][1]["res"]
                second = " | other side driver %d player %d" % (s2["driver"]["frames"], s2["player"]["frames"])
            if first["steal"].get("fit_residual", -1) > 0.03:
                print("  (carjacker fit residual %.1f cm: the delta is rough here)" % (first["steal"]["fit_residual"] * 100))
            print("REPLAY %-15s %-12s driver %3d (%.2f m %s) player %3d (%.2f m %s) elbow %+.1f cm | game driver %3d player %3d %s%s" % (
                vid, first["key"], res["driver"]["frames"], res["driver"]["deep"], res["driver"]["what"], res["player"]["frames"],
                res["player"]["deep"], res["player"]["what"], elbow * 100, gd, gp, ge.split("over")[-1] if ge else "", second))
            for who in ("driver", "player"):
                tm = res[who].get("times", {})
                print("   %s by step: %s" % (who, ", ".join("%s %d" % kv for kv in sorted(res[who].get("phases", {}).items()))))
                print("   %s %s" % (who, ", ".join("%s %d (%.2f-%.2f s, %.2f m)" % (k, n, tm[k][0], tm[k][1], tm[k][2]) for k, n in sorted(res[who]["tally"].items(), key=lambda kv: -kv[1]))))
            tot["driver"] += res["driver"]["frames"]
            tot["player"] += res["player"]["frames"]
            tot["game_driver"] += max(0, gd)
            tot["game_player"] += max(0, gp)
            summary[vid] = {"key": first["key"], "driver": res["driver"]["frames"], "player": res["player"]["frames"],
                            "deep_driver": round(res["driver"]["deep"], 3), "deep_player": round(res["player"]["deep"], 3),
                            "elbow": round(elbow, 3), "game_driver": gd, "game_player": gp}
        print("REPLAYTOTAL driver %d player %d (game's own run: driver %d player %d) over %d vehicles" % (
            tot["driver"], tot["player"], tot["game_driver"], tot["game_player"], len(rows)))
        with open(os.path.join(out_dir, "replay.json"), "w", encoding="utf8") as f:
            json.dump(summary, f, indent=1)
        if arg("sheet") is not None or "--sheet" in sys.argv:
            import pull_replay_sheet
            pull_replay_sheet.sheet(rows, out_dir)


if __name__ == "__main__":
    main()
