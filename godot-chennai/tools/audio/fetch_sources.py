#!/usr/bin/env python3
"""Downloads recordings from the Internet Archive and OpenGameArt, with their licence metadata,
for import_recordings.py (decision G-884). Same cache layout as fetch_commons.py.

    python3 tools/audio/fetch_sources.py --cache <dir> "IA:<item>/<path in the item>" "OGA:<slug>#<file>" ...

IA:  an item of the Internet Archive whose `licenseurl` is CC0 / public domain / CC-BY; the item's
     creator is the author (the Sunset Editorial and Designer's Choice libraries are CC0).
OGA: a content page of opengameart.org: the licence is read from the page (CC0, CC-BY only), the
     author is the submitter, the file is `sites/default/files/<file>`.
Writes <dir>/dl/<file> and <dir>/meta_sources.json (title -> url, file_url, licence, artist,
original, local). One request at a time, a descriptive User-Agent without personal data.
"""
import argparse
import html
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

UA = "ChennaiGameAudioTool/1.0 (open-source game; sound licence research)"


def get(url, tries=6):
    for _ in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=180) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 503):
                time.sleep(min(int(e.headers.get("Retry-After", "15")), 120) + 1)
                continue
            raise
    raise SystemExit("gave up on " + url)


def ia_licence(url):
    u = (url or "").lower()
    if "publicdomain/zero" in u:
        return "CC0"
    if "publicdomain" in u:
        return "Public domain"
    m = re.search(r"/licenses/by/(\d\.\d)", u)
    return "CC BY " + m.group(1) if m else ""


def acceptable(lic):
    return lic in ("CC0", "Public domain") or bool(re.match(r"CC BY \d\.\d$", lic))


def one_ia(title):
    item, path = title[3:].split("/", 1)
    md = json.loads(get("https://archive.org/metadata/" + item))
    lic = ia_licence(md["metadata"].get("licenseurl", ""))
    if not acceptable(lic):
        raise SystemExit("REFUSED licence %r for %s" % (lic, title))
    names = {f["name"] for f in md["files"]}
    if path not in names:
        raise SystemExit("not in item: " + title)
    creator = md["metadata"].get("creator") or ""
    if isinstance(creator, list):
        creator = ", ".join(creator)
    # The Sunset Editorial / USC Cinema libraries name no creator: they are CC0 and say where they come from.
    artist = creator or "USC Cinema / Sunset Editorial Collection (%s)" % md["metadata"].get("title", item)
    return {"url": "https://archive.org/details/" + item,
            "file_url": "https://archive.org/download/%s/%s" % (item, urllib.parse.quote(path)),
            "licence": lic, "artist": html.unescape(artist), "original": os.path.basename(path), "item_title": md["metadata"].get("title", "")}


def one_oga(title):
    slug, name = title[4:].split("#", 1)
    page = get("https://opengameart.org/content/" + slug).decode("utf8", "replace")
    lics = re.findall(r"license-name'>([^<]+)<", page)
    lic = {"CC0": "CC0", "CC-BY 3.0": "CC BY 3.0", "CC-BY 4.0": "CC BY 4.0"}.get(lics[0] if lics else "", "")
    if not lic or len(set(lics)) > 1 and not all(acceptable({"CC0": "CC0", "CC-BY 3.0": "CC BY 3.0", "CC-BY 4.0": "CC BY 4.0"}.get(x, "")) for x in lics):
        raise SystemExit("REFUSED licence %r for %s" % (lics, title))
    who = re.search(r'href="/users/[^"]*"[^>]*>([^<]+)<', page)
    return {"url": "https://opengameart.org/content/" + slug,
            "file_url": "https://opengameart.org/sites/default/files/" + urllib.parse.quote(name),
            "licence": lic, "artist": html.unescape(who.group(1).strip()) if who else "unknown", "original": name}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", required=True)
    ap.add_argument("titles", nargs="+")
    args = ap.parse_args()
    dl = os.path.join(args.cache, "dl")
    os.makedirs(dl, exist_ok=True)
    out = os.path.join(args.cache, "meta_sources.json")
    meta = json.load(open(out, encoding="utf-8")) if os.path.exists(out) else {}
    for title in args.titles:
        m = one_ia(title) if title.startswith("IA:") else one_oga(title)
        local = os.path.abspath(os.path.join(dl, re.sub(r"[^A-Za-z0-9._-]", "_", title.split(":", 1)[1])))
        if not os.path.exists(local):
            print("downloading", title)
            with open(local, "wb") as f:
                f.write(get(m["file_url"]))
            time.sleep(1)
        m["local"] = local
        meta[title] = m
        with open(out, "w", encoding="utf-8") as f:
            json.dump(meta, f, indent=1, ensure_ascii=False)
    print("wrote", out)


if __name__ == "__main__":
    main()
