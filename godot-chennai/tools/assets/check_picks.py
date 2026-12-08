"""Re-checks the licence and origin of every Sketchfab pick through the public model API (no token):

    python -I tools/assets/check_picks.py --out-dir D:/tmp-build/fragments/foundation \
        [--src D:/chennai-asset-src] [--no-preview] [ids...]

For each pick in sketchfab_picks.json: the licence label (only CC0 or CC Attribution pass), the
'noai' tag, and a scan of name, description and tags for signs of a game rip or doubtful origin
(GTA, rip, extracted, exported from, game asset, mod, leaked, resell, 'do not', permission, NoAI,
'not for', AI/Meshy and similar). Lines of the description that state extra terms (credit,
licence, permission, commercial use...) are recorded verbatim. Real brand names in the title are
flagged (the model must be debranded before use). The largest thumbnail is saved as
<src>/<id>/preview.jpg after checking it really is a JPEG or PNG.

Writes licence_check.json and licence_check.md into --out-dir. Verdict per pick: fail (licence
not allowed, NoAI, or excluded by the owner), needs-owner (a hard origin flag or extra artist
terms), pass. The description text is untrusted data: it is only matched and quoted, never run.
"""
from __future__ import annotations

import argparse
import io
import json
import re
import time
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image

PICKS = Path(__file__).resolve().parent / "sketchfab_picks.json"
API = "https://api.sketchfab.com/v3/models/"
AGENT = {"User-Agent": "asset-licence-check/1.0"}
OWNER_EXCLUDED = {"K1": "excluded by the owner (its description says the earlier version was a leaked paid model)"}
# Reviewed by hand on 27 Nov 2026: extra-terms lines that do not add anything beyond CC BY / CC0.
ADJUDICATED = {
    "N1": "generic boilerplate: defers to the selected licence (CC BY); we ship a modified model inside the game, not the original standalone",
    "BAN1": "asks for credit to the artist and the project; CC BY needs credit anyway: credit 'Lorna Inman (Girmit project, Nutkhut)'",
}

# Hard flags: a sign the model may not be the uploader's to licence.
HARD = [
    (r"\bGTA\b|grand theft", "GTA"),
    (r"\brip(ped|s)?\b", "rip"),
    (r"\bextracted\b", "extracted"),
    (r"\bexported from\b", "exported from"),
    (r"\bleak(ed)?\b", "leaked"),
    (r"\bresell", "resell"),
    (r"\bno ?ai\b", "NoAI"),
    (r"\bfrom the game\b|\bin-game model\b|\bgame rip\b", "from a game"),
    (r"\b(forza|assetto|euro truck|ets2|beamng|need for speed|nfs|gran turismo|cities skylines|msfs|flight simulator|roblox|minecraft|fortnite|pubg|free fire)\b", "named game"),
]
# Soft flags: worth a look, often harmless ("game asset", "mod", "AI generated").
SOFT = [
    (r"\bgame[- ]asset", "game asset"),
    (r"\bmods?\b", "mod"),
    (r"\bdo not\b|\bdon'?t\b", "do not"),
    (r"\bpermission\b", "permission"),
    (r"\bnot for\b", "not for"),
    (r"\bAI\b", "AI"),
    (r"\bmeshy\b|\btripo\b|\bluma\b|\bcsm\b|\brodin\b|\bhunyuan\b|\btrellis\b|\bgenerated\b", "AI tool / generated"),
    (r"\bscan(ned)?\b|photogrammetry|polycam|trnio|lidar", "scan (check for people, logos)"),
]
STRONG_TERMS = re.compile(r"resell|\bsell|redistribut|permission|not for|personal use|prohibit|forbidden|royalt|don'?t|do not|\bmust\b", re.I)
TERMS = re.compile(r"credit|licen[cs]e|attribut|permission|commercial|allowed|forbidden|prohibit|do not|don'?t|"
                   r"must|please|terms|copyright|©|sell|redistribut|not for|personal use|royalt", re.I)
BRANDS = re.compile(r"\b(suzuki|maruti|toyota|tata|bajaj|pulsar|honda|activa|mahindra|bolero|airbus|boeing|"
                    r"innova|kijang|swift|dzire|wagon ?r|hero|tvs|royal enfield|ashok leyland|eicher|hyundai|"
                    r"conion|indian railways|irctc|polycam|iphone|ipad)\b", re.I)


def get_json(url: str) -> dict:
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(30 * (attempt + 1))
    raise RuntimeError("still rate limited")


def save_preview(info: dict, dest: Path) -> dict:
    imgs = (info.get("thumbnails") or {}).get("images") or []
    if not imgs:
        return {"preview": "none offered"}
    best = max(imgs, key=lambda i: (i.get("width") or 0) * (i.get("height") or 0))
    url = best.get("url") or ""
    if not url.startswith("https://"):
        return {"preview": "refused non-https url"}
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as r:
        data = r.read(20_000_000)
    if not (data[:3] == b"\xff\xd8\xff" or data[:8] == b"\x89PNG\r\n\x1a\n"):
        return {"preview": "not a JPEG or PNG; not saved"}
    im = Image.open(io.BytesIO(data))
    im.verify()
    im = Image.open(io.BytesIO(data)).convert("RGB")
    dest.mkdir(parents=True, exist_ok=True)
    im.save(dest / "preview.jpg", "JPEG", quality=90)  # re-encoded: nothing but pixels is kept
    return {"preview": f"{im.width}x{im.height}"}


def scan(text: str, rules) -> list[dict]:
    hits = []
    for pat, label in rules:
        for m in re.finditer(pat, text, flags=re.I if label != "AI" else 0):
            a, b = max(0, m.start() - 60), min(len(text), m.end() + 60)
            hits.append({"flag": label, "context": text[a:b].replace("\n", " ").strip()})
            break
    return hits


def check(pid: str, pick: dict, src: Path, preview: bool) -> dict:
    info = get_json(API + pick["uid"])
    lic = (info.get("license") or {}).get("label") or ""
    tags = [t.get("name", "") for t in info.get("tags") or []]
    cats = [c.get("name", "") for c in info.get("categories") or []]
    desc = info.get("description") or ""
    name = info.get("name") or ""
    text = "\n".join([name, desc, " ".join(tags)])
    hard = scan(text, HARD)
    soft = scan(text, SOFT)
    terms = [ln.strip() for ln in re.split(r"[\r\n]+", desc) if ln.strip() and TERMS.search(ln)]
    brands = sorted({m.group(0) for m in BRANDS.finditer(name + " " + " ".join(tags))}, key=str.lower)
    lic_ok = lic == "CC Attribution" or lic.startswith("CC0")
    noai = any(t.lower() == "noai" for t in tags)
    reasons = []
    if not lic_ok:
        reasons.append(f"licence {lic!r}")
    if noai:
        reasons.append("tagged noai")
    if pid in OWNER_EXCLUDED:
        reasons.append(OWNER_EXCLUDED[pid])
    if reasons:
        verdict = "fail"
    elif hard or (any(STRONG_TERMS.search(t) for t in terms) and pid not in ADJUDICATED):
        verdict = "needs-owner"
    else:
        verdict = "pass"
    row = {
        "id": pid, "uid": pick["uid"], "name": name, "artist": (info.get("user") or {}).get("displayName"),
        "url": info.get("viewerUrl"), "licence": lic, "licence_url": (info.get("license") or {}).get("url"),
        "noai_tag": noai, "tags": tags, "categories": cats, "faces": info.get("faceCount"),
        "ai_generated_pick": pick.get("ai_generated", False), "hard_flags": hard, "soft_flags": soft,
        "extra_terms_verbatim": terms, "brand_words": brands, "verdict": verdict, "fail_reasons": reasons,
        "adjudication": ADJUDICATED.get(pid, ""),
    }
    if preview:
        try:
            row.update(save_preview(info, src / pid))
        except Exception as e:  # noqa: BLE001 - report and carry on
            row["preview"] = f"failed: {e}"
    return row


def md_escape(s: str) -> str:
    return s.replace("|", "\\|").replace("\n", " ")


def write_md(rows: list[dict], path: Path) -> None:
    out = ["# Sketchfab picks: licence and origin re-check", "",
           f"Checked {time.strftime('%Y-%m-%d %H:%M')} through the public API (api.sketchfab.com/v3/models/<uid>).",
           "Verdict: **fail** = licence not CC0/CC BY, tagged NoAI, or excluded by the owner; "
           "**needs-owner** = a hard origin flag or extra artist terms to accept; **pass** otherwise. "
           "Brand words in a title mean the model must be debranded (badges, grille logos, plates, lettering) before use.", "",
           "| id | name | artist | licence | verdict | flags | brand words | extra terms (verbatim) |",
           "|---|---|---|---|---|---|---|---|"]
    for r in rows:
        if "error" in r:
            out.append(f"| {r['id']} | | | | error | {md_escape(r['error'])} | | |")
            continue
        flags = [f"**{h['flag']}**" for h in r["hard_flags"]] + [h["flag"] for h in r["soft_flags"]]
        if r["noai_tag"]:
            flags.insert(0, "**noai tag**")
        if r["ai_generated_pick"]:
            flags.append("AI-generated (owner allowed)")
        verdict = r["verdict"] + (f" ({'; '.join(r['fail_reasons'])})" if r["fail_reasons"] else "")
        if r.get("adjudication"):
            verdict += f" (reviewed: {md_escape(r['adjudication'])})"
        terms = " / ".join(md_escape(t)[:300] for t in r["extra_terms_verbatim"])
        out.append(f"| {r['id']} | {md_escape(r['name'])} | {md_escape(r['artist'] or '')} | {r['licence']} | {verdict} | "
                   f"{', '.join(flags)} | {', '.join(r['brand_words'])} | {terms} |")
    out += ["", "## Flag contexts", ""]
    for r in rows:
        for h in r.get("hard_flags", []) + r.get("soft_flags", []):
            out.append(f"- {r['id']} `{h['flag']}`: \u201c{md_escape(h['context'])}\u201d")
    path.write_text("\n".join(out) + "\n", encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--src", default="D:/chennai-asset-src")
    ap.add_argument("--no-preview", action="store_true")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    picks = json.loads(PICKS.read_text(encoding="utf-8"))["picks"]
    rows = []
    for pid in a.ids or list(picks):
        try:
            row = check(pid, picks[pid], Path(a.src), not a.no_preview)
        except Exception as e:  # noqa: BLE001
            row = {"id": pid, "error": str(e), "verdict": "error"}
        rows.append(row)
        print(pid, row["verdict"], row.get("licence", ""), row.get("preview", ""), flush=True)
        time.sleep(0.5)
    out = Path(a.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    (out / "licence_check.json").write_text(json.dumps(rows, indent=1, ensure_ascii=False), encoding="utf-8")
    write_md(rows, out / "licence_check.md")
    summary: dict[str, list[str]] = {}
    for r in rows:
        summary.setdefault(r["verdict"], []).append(r["id"])
    print(json.dumps(summary))


if __name__ == "__main__":
    main()
