"""Publishes or removes a submission on the loader-art branch. The issue is untrusted input:
read from the event file, never passed through a shell."""
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

BRANCH = "loader-art"
SIDE_MIN, SIDE_MAX = 920, 2048
BYTES_MAX = 8 << 20  # the app's download limit
ATTACHMENT = re.compile(r"https://github\.com/user-attachments/assets/[0-9a-f-]{36}")


def run(*args, cwd=None, check=True):
    return subprocess.run(args, cwd=cwd, check=check).returncode


def field(body, name):
    found = re.search(r"^### %s\s*$(.*?)(?=^### |\Z)" % re.escape(name), body, re.M | re.S)
    text = found.group(1).strip() if found else ""
    return "" if text == "_No response_" else text


def line(text, limit=60):
    return "".join(c for c in " ".join(text.split()) if c.isprintable())[:limit]


def picture_of(body):
    found = ATTACHMENT.search(field(body, "Picture"))
    if not found:
        raise ValueError("there is no attached picture.")
    with urllib.request.urlopen(found.group(0), timeout=60) as reply:
        data = reply.read(BYTES_MAX + 1)
    if len(data) > BYTES_MAX:
        raise ValueError("the file is larger than 8 MB.")
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError("the file is not a PNG.")
    width, height = struct.unpack(">II", data[16:24])
    if width != height or not SIDE_MIN <= width <= SIDE_MAX:
        raise ValueError("it is %d x %d; it has to be square, 920 to 2048 pixels." % (width, height))
    return data


def change(number, entry, picture):
    """Commits the list with this issue's entry replaced (entry None: removed). False if nothing changed."""
    remote = "https://x-access-token:%s@github.com/%s.git" % (os.environ["GH_TOKEN"], os.environ["GITHUB_REPOSITORY"])
    for _attempt in range(5):  # another approval may push first
        work = Path(tempfile.mkdtemp())
        if run("git", "ls-remote", "--exit-code", "--heads", remote, BRANCH, check=False) == 0:
            run("git", "clone", "--quiet", "--depth", "1", "--branch", BRANCH, remote, str(work))
        else:
            run("git", "init", "--quiet", "--initial-branch", BRANCH, cwd=work)
            run("git", "remote", "add", "origin", remote, cwd=work)
        listing = work / "banners.json"
        entries = json.loads(listing.read_text()) if listing.exists() else []
        kept = [e for e in entries if e["id"] != number]
        art = work / "art" / ("%d.png" % number)
        if entry:
            art.parent.mkdir(exist_ok=True)
            art.write_bytes(picture)
            kept.append(entry)
        elif len(kept) == len(entries):
            return False
        else:
            art.unlink(missing_ok=True)
        listing.write_text(json.dumps(kept, indent=1, ensure_ascii=False) + "\n")
        run("git", "add", "--all", cwd=work)
        run("git", "config", "user.name", "github-actions[bot]", cwd=work)
        run("git", "config", "user.email", "41898282+github-actions[bot]@users.noreply.github.com", cwd=work)
        run("git", "commit", "--quiet", "--allow-empty", "-m", "%s loader art #%d" % ("Publish" if entry else "Remove", number), cwd=work)
        if run("git", "push", "--quiet", "origin", BRANCH, cwd=work, check=False) == 0:
            return True
    raise RuntimeError("could not push to " + BRANCH)


def edited_after_sending(repo, number):
    """Whether the issue's text changed after it was opened: what was reviewed may not be what the label publishes."""
    owner, name = repo.split("/")
    query = "query($o:String!,$n:String!,$i:Int!){repository(owner:$o,name:$n){issue(number:$i){lastEditedAt}}}"
    out = subprocess.run(["gh", "api", "graphql", "-f", "query=" + query, "-F", "o=" + owner, "-F", "n=" + name, "-F", "i=%d" % number],
                         check=True, capture_output=True, text=True).stdout
    return json.loads(out)["data"]["repository"]["issue"]["lastEditedAt"] is not None


def main():
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    issue = event["issue"]
    number = int(issue["number"])
    if event["action"] != "labeled":
        change(number, None, None)
        return
    body = (issue.get("body") or "").replace("\r\n", "\n")
    repo = os.environ["GITHUB_REPOSITORY"]
    if edited_after_sending(repo, number):
        run("gh", "issue", "edit", str(number), "--repo", repo, "--remove-label", "approved", check=False)
        run("gh", "issue", "comment", str(number), "--repo", repo, "--body",
            "This submission was edited after it was sent, so it cannot be published. Please send it again as a new one.")
        sys.exit(1)
    try:
        picture = picture_of(body)
    except ValueError as problem:
        run("gh", "issue", "comment", str(number), "--repo", repo, "--body", "We could not publish this picture: %s" % problem)
        sys.exit(1)
    link = field(body, "Link")
    entry = {
        "id": number,
        "file": "art/%d.png" % number,
        "title": line(field(body, "Title")),
        "artist": line(field(body, "Artist name")),
        "url": link if re.fullmatch(r"https://[^\s\"<>]{1,200}", link) else "",
        "license": "",
    }
    change(number, entry, picture)
    run("gh", "issue", "comment", str(number), "--repo", repo, "--body", "Approved. Your picture will appear on Pawlette's launch window in an upcoming week.")
    run("gh", "issue", "close", str(number), "--repo", repo)


if __name__ == "__main__":
    main()
