#!/usr/bin/env python3
"""Reads the update list (from updates.sh) and prints what really changed in each project's code: one line of JSON per project, as soon as it's known.
Only reads public pages: Arch's or the AUR's build recipe says where the code lives, then that site compares the two versions."""
import concurrent.futures as cf, email.header, glob, hashlib, json, os, re, sys, threading, time, urllib.error, urllib.parse, urllib.request

CACHE = os.path.expanduser("~/.cache/livebar/changes"); os.makedirs(CACHE, exist_ok=True)
CODE = re.compile(r"\.(c|h|cc|cpp|hpp|hh|rs|go|py|js|ts|lua|vim|sh|java|zig|qml|S)$"); DULL = re.compile(r"test|vendor|generated|single_include|version|example|/po/|autoload/dist|Makefile", re.I)

BUDGET, SLOTS = 40, {}                                              # stop after this many seconds; few requests at once per site, to be polite
START = time.monotonic()

def get(url, limit=2_000_000):
    left = BUDGET - (time.monotonic() - START)
    if left < 1: raise TimeoutError("out of time")
    with SLOTS.setdefault(urllib.parse.urlparse(url).netloc, threading.Semaphore(12)),  urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "update-viewer"}), timeout=min(8, left)) as r: return r.read(limit).decode(errors="replace")

def bases():
    """Package name -> the project it's built from (vim-runtime comes from "vim")."""
    out = {}
    for path in glob.glob("/var/lib/pacman/local/*/desc"):
        with open(path) as f: text = f.read(3000)
        name = re.search(r"%NAME%\n(.+)", text); base = re.search(r"%BASE%\n(.+)", text)
        if name: out[name[1]] = base[1] if base else name[1]
    return out

def mail(text):
    """Commits and diffs from a page of patches. Big ones are cut off; the count at the top is still right."""
    count = re.search(r"^Subject: \[PATCH \d+/(\d+)\]", text, re.M); parts = re.split(r"^From [0-9a-f]{40} .*\n", text, flags=re.M)[1:]
    plain = lambda t: str(email.header.make_header(email.header.decode_header(t))) if "=?" in t else t      # =?UTF-8?q?...?= -> readable
    titles = [re.sub(r"\s+", " ", plain(re.sub(r"\n ", " ", m[1]))).strip() for p in parts if (m := re.search(r"^Subject: (?:\[PATCH[^\]]*\] ?)?((?:.+)(?:\n .+)*)", p, re.M))]; files = []
    for part in re.split(r"^diff --git ", text, flags=re.M)[1:]:
        patch = re.split(r"^-- $", part[part.find("\n@@") + 1:], flags=re.M)[0] if "\n@@" in part else ""
        files.append((part.split("\n")[0].split(" b/")[-1], patch, len(re.findall(r"^\+", patch, re.M)), len(re.findall(r"^-", patch, re.M))))
    return {"count": int(count[1]) if count else len(titles), "titles": titles, "files": files}
ELSEWHERE = {"linux": ("https://github.com/archlinux/linux#tag=v", lambda v: re.sub(r"\.arch", "-arch", v)), "qemu": ("https://gitlab.com/qemu-project/qemu#tag=v", str), "rust": ("https://github.com/rust-lang/rust#tag=", str)}      # recipes that only name a download
PATCH = 400_000                                                       # read at most this much of a patch

def bare(v): return re.sub(r"^\d+:", "", v).rsplit("-", 1)[0]          # 1:2.3-4 -> 2.3

def refs(source, old, new):
    """The names of the old and new version in the project's own repo."""
    a, b = bare(old), bare(new)
    if source.startswith("https://github.com/archlinux/linux#"): a, b = (v.replace(".arch", "-arch") for v in (a, b))
    if (x := re.search(r"g([0-9a-f]{7,40})$", a)) and (y := re.search(r"g([0-9a-f]{7,40})$", b)): return x[1], y[1]
    m = re.search(r"#(?:tag|commit)=([^?&]+)", source) or re.search(r"/(?:refs/tags|archive|download)/(?:refs/tags/)?([^/]+?)(?:\.tar\.\w+|\.zip|/|$)", source)
    if not m: return None
    for write in (str, lambda v: v.replace(".", "_"), lambda v: v.replace(".", "-"), lambda v: re.sub(r"\.(?=[^.]*$)", "-", v)):      # 1.2.3 can be written 1_2_3, 1-2-3 or 1.2-3
        if write(b) in m[1]: return m[1].replace(write(b), write(a)), m[1]
    if v := re.search(r"\d+(\.\d+)+", m[1]): return m[1].replace(v[0], a), m[1].replace(v[0], b)      # the recipe is already newer than this update
    return None

def compare(source, old, new):
    r = refs(source, old, new); m = re.search(r"https?://([^/]+)/([^#?]+)", source)
    if not r or not m: return None
    host, path = m[1], re.sub(r"\.git$", "", m[2].strip("/")); a, b = r
    if host == "github.com":
        repo = "/".join(path.split("/")[:2]).removesuffix(".git"); url = f"https://github.com/{repo}/compare/{a}...{b}"
        try: text = get(url + ".patch", PATCH)
        except urllib.error.HTTPError as e:
            if e.code == 404: raise
            text = ""
        if "\nSubject: " not in text:                                  # too big for a patch page: ask the slower way, which GitHub limits to 60 an hour
            d = json.loads(get(f"https://api.github.com/repos/{repo}/compare/{a}...{b}", 8_000_000))
            return {"count": d["total_commits"], "titles": [c["commit"]["message"].split("\n")[0] for c in d["commits"]], "url": url, "partial": True, "files": [(f["filename"], f.get("patch", ""), f["additions"], f["deletions"]) for f in d.get("files", [])]}
        return mail(text) | {"url": url, "partial": len(text) >= PATCH * .95}
    if "sourceware" in host or host == "codeberg.org":
        d = json.loads(get(f"https://{host}/api/v1/repos/{path}/compare/{a}...{b}")); titles = [c["commit"]["message"].split("\n")[0] for c in d["commits"]]; files = []
        for c in d["commits"][:6]:                                      # this site has no combined diff, so read a few single ones
            for part in re.split(r"^diff --git ", get(f"https://{host}/{path}/commit/{c['sha']}.diff"), flags=re.M)[1:]:
                patch = part[part.find("\n@@") + 1:] if "\n@@" in part else ""
                files.append((part.split(" b/", 1)[-1].split("\n")[0], patch, len(re.findall(r"^\+", patch, re.M)), len(re.findall(r"^-", patch, re.M))))
        return {"count": d.get("total_commits", len(titles)), "titles": titles[::-1], "url": f"https://{host}/{path}/compare/{a}...{b}", "files": files, "partial": len(titles) > 6}
    if re.search(r"kernel\.org|cgit|savannah|freedesktop\.org/(?!.*gitlab)", host) and "gitlab" not in host:
        url = f"https://{host}/{m[2].strip('/')}/patch/?id={b}&id2={a}"; text = get(url, PATCH); return mail(text) | {"url": url, "partial": len(text) >= PATCH * .95}
    d = json.loads(get(f"https://{host}/api/v4/projects/{urllib.parse.quote(path, safe='')}/repository/compare?from={a}&to={b}"))      # GitLab
    return {"count": len(d["commits"]), "titles": [c["title"] for c in d["commits"]], "url": f"https://{host}/{path}/-/compare/{a}...{b}",
            "files": [(f["new_path"], f["diff"], len(re.findall(r"^\+", f["diff"], re.M)), len(re.findall(r"^-", f["diff"], re.M))) for f in d["diffs"]]}

def pieces(files):
    """A few short, interesting bits of the diff: real code that was replaced, not tests or generated files."""
    found = []
    for name, patch, *_ in files:
        for hunk in re.split(r"^@@.*?@@.*\n?", patch, flags=re.M)[1:]:
            lines = [l for l in hunk.split("\n") if l and l[0] in "+- "]; plus = sum(l[0] == "+" for l in lines); minus = sum(l[0] == "-" for l in lines)
            if not plus: continue
            first = next(i for i, l in enumerate(lines) if l[0] != " "); cut = lines[max(0, first - 2):][:13]
            score = (4 if CODE.search(name) else 0) - (5 if DULL.search(name) else 0) + (3 if minus else 0) + min(plus, 6) * .4 - max(0, plus + minus - 12) * .15 - (2 if all(re.match(r"[-+ ]\s*(//|/?\*|#|$)", l) for l in cut) else 0)
            found.append((score, name, [[l[0], l[1:].replace("\t", "    ")[:110]] for l in cut]))
    found.sort(key=lambda f: -f[0]); best, seen = [], set()
    for score, name, lines in found:
        if name not in seen: best.append({"file": name, "lines": lines}); seen.add(name)
        if len(best) == 3: break
    return best

def look(base, group):
    p = group[0]; out = {"base": base, "names": [g["name"] for g in group], "old": p["old"], "new": p["new"], "restart": any(g["restart"] for g in group), "count": 0, "files": 0, "add": 0, "del": 0, "titles": [], "pieces": [], "url": "", "note": ""}
    key = f"{CACHE}/{base}-{hashlib.sha1((p['old'] + p['new']).encode()).hexdigest()[:12]}.json"
    if os.path.exists(key): return json.load(open(key)) | {"names": out["names"]}
    if bare(p["old"]) == bare(p["new"]): return out | {"note": "Rebuilt by Arch. The code itself is the same."}
    try:
        known = f"{CACHE}/{base}.sources"                              # where the code lives rarely changes, so only ask once
        fresh = lambda: get(f"https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h={base}" if p["from"] == "aur" else f"https://gitlab.archlinux.org/archlinux/packaging/packages/{base.replace('+', 'plus')}/-/raw/main/.SRCINFO")
        if os.path.exists(known): recipe = open(known).read()
        else:
            recipe = "\n".join(l.replace(bare(p["new"]), "@VERSION@") for l in fresh().split("\n") if re.match(r"\s*source", l)); open(known, "w").write(recipe)
        recipe = recipe.replace("@VERSION@", bare(p["new"]))
        if base in ELSEWHERE: where, write = ELSEWHERE[base]; recipe = f"source = {where}{write(bare(p['new']))}\n"
        c = next(filter(None, (compare(s, p["old"], p["new"]) for s in re.findall(r"^\s*source\w* = (.+)$", recipe, re.M))), None)
        if not c: return out | {"note": "This project doesn't publish its code changes in a way I can read."}
        titles = [t for t in reversed(c["titles"]) if not re.match(r"(merge |release |v?\d[\d.]*$|bump version|regenerate|news\b)", t, re.I)]
        out |= {"count": c["count"], "files": len(c["files"]), "add": sum(f[2] for f in c["files"]), "del": sum(f[3] for f in c["files"]), "titles": titles[:40], "pieces": pieces(c["files"]), "url": c["url"], "partial": c.get("partial", False)}
        if not c["count"] and not c["files"]: return out | {"note": "Couldn't find what's different."}
        with open(key, "w") as f: json.dump(out, f)
    except Exception as e: out["note"] = "Couldn't load the changes right now."; print(base, repr(e), file=sys.stderr)
    return out

if __name__ == "__main__":
    project, groups = bases(), {}
    for p in json.load(sys.stdin)["list"]: groups.setdefault((project.get(p["name"], p["name"]), bare(p["new"])), []).append(p)
    for path in glob.glob(CACHE + "/*"):
        if time.time() - os.path.getmtime(path) > 60 * 86400: os.remove(path)
    order = sorted(groups.items(), key=lambda g: not any(p["restart"] for p in g[1]))      # the important ones first
    pool = cf.ThreadPoolExecutor(32)
    for job in cf.as_completed([pool.submit(look, base, g) for (base, _), g in order]): print(json.dumps(job.result()), flush=True)
