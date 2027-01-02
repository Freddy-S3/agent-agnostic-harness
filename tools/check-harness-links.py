"""Check relative Markdown link destinations in tracked skills and instructions."""

import re
import subprocess
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
INLINE_CODE = re.compile(r"(`+).*?\1(?!`)")
DESTINATION = r"(?:<([^>]+)>|([^\s)]+))"
LINK = re.compile(r"(?<!\\)\[[^\]]*\]\(\s*" + DESTINATION)
REFERENCE = re.compile(r"^ {0,3}\[[^\]]+\]:\s*" + DESTINATION)


def relative_links(source):
    fence = None
    for number, line in enumerate(source.read_text(encoding="utf-8-sig").splitlines(), 1):
        marker = FENCE.match(line)
        if marker:
            ticks, tail = marker.groups()
            if fence is None:
                fence = ticks
            elif ticks.startswith(fence) and not tail.strip():
                fence = None
            continue
        if fence:
            continue

        line = INLINE_CODE.sub("", line)
        matches = list(LINK.finditer(line))
        reference = REFERENCE.match(line)
        if reference:
            matches.append(reference)
        for match in matches:
            address = match[1] or match[2]
            if address.startswith(("/", "~", "$", "#")) or re.match(r"^[\w+.-]+:", address):
                continue
            path = unquote(urlsplit(address).path)
            if path:
                yield number, path


def main():
    names = subprocess.check_output(
        ["git", "ls-files", "-z", "--", "AGENTS.md", "skills", "instructions"], cwd=ROOT
    ).decode().split("\0")
    failures = []
    checked = 0
    for name in names:
        if not name.endswith(".md"):
            continue
        source = ROOT / name
        for number, path in relative_links(source):
            checked += 1
            target = (source.parent / path).resolve()
            if not target.is_relative_to(ROOT) or not target.exists():
                failures.append(f"{name}:{number}: unresolved repository link {path}")

    if failures:
        print("\n".join(failures))
        return 1
    print(f"Checked {checked} relative Markdown link destinations.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
