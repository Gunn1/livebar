#!/usr/bin/env python3
"""info.py NAME repo|aur: what the update panel shows when you click an update, as JSON. Only looks things up."""
import glob, json, os, re, subprocess, sys

name, source = sys.argv[1:3]
env = dict(os.environ, LC_ALL="C", COLUMNS="100000")

def ask(*cmd):
    """Run pacman or yay and return its "Key : value" lines."""
    try: text = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=20).stdout
    except (OSError, subprocess.TimeoutExpired): return {}
    return {m[1]: m[2].strip() for m in re.finditer(r"^(\S[^:\n]*?) *: (.*)$", text, re.M)}

fresh = f"{os.environ.get('TMPDIR', '/tmp')}/checkup-db-{os.getuid()}"      # the newer lists that checkupdates downloaded
new = ask("yay", "-Si", "--aur", "--", name) if source == "aur" else ask("pacman", "-Si", "--dbpath", fresh, "--", name)
have = ask("pacman", "-Qi", "--", name)

base = name                                                                  # vim-runtime is built from "vim"
for path in glob.glob(f"/var/lib/pacman/local/{glob.escape(name)}-*/desc"):
    text = open(path).read()
    if f"%NAME%\n{name}\n" in text and (m := re.search(r"%BASE%\n(.+)", text)): base = m[1]

site = new.get("URL") or have.get("URL") or ""
if not re.match(r"https?://", site): site = ""
if m := re.match(r"https://github\.com/[^/]+/[^/]+", site): changes = m[0].removesuffix(".git") + "/releases"
elif source == "aur": changes = f"https://aur.archlinux.org/cgit/aur.git/log/?h={base}"
else: changes = f"https://gitlab.archlinux.org/archlinux/packaging/packages/{base.replace('+', 'plus')}/-/commits/main"

needed = [] if have.get("Required By", "None") == "None" else have["Required By"].split()
if len(needed) > 3: used = f"{', '.join(needed[:3])} and {len(needed) - 3} more"
else: used = ", ".join(needed)
built = re.sub(r"^\w+ (\w+) +(\d+) [\d:]+ (?:[A-Z]+ )?(\d{4}).*", r"\1 \2, \3", new.get("Build Date", ""))
facts = [["Download", new.get("Download Size", "")], ["Installed size", new.get("Installed Size") or have.get("Installed Size", "")], ["Built", built],
         ["Why you have it", "You installed it" if have.get("Install Reason", "").startswith("Explicitly") else "Another package needs it"], ["Needed by", used or "Nothing"]]
print(json.dumps({"about": new.get("Description") or have.get("Description", ""), "facts": [f for f in facts if f[1]], "site": site, "changes": changes}))
