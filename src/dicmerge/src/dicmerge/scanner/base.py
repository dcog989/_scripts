import hashlib
import re
from pathlib import Path

from dicmerge.output import render_words
from dicmerge.util import read_text_with_fallback

# Chromium-based apps (Obsidian, OpenCode) end the file with an MD5 of the words
# above it, so the app can tell an external edit from its own. The app discards
# every word when that checksum does not match, so a checksum line must never be
# read or written as a word.
CHECKSUM_PREFIX = "checksum_v1 = "
_CHECKSUM_RE = re.compile(r"^checksum_v1 = [0-9a-f]{32}$")


def is_checksum_line(line: str) -> bool:
    return _CHECKSUM_RE.match(line) is not None


def checksum(text: str) -> str:
    return hashlib.md5(text.encode("utf-8"), usedforsecurity=False).hexdigest()


class Scanner:
    skip_header: int = 0

    def read(self, path: Path) -> list[str]:
        words: list[str] = []
        for lineno, line in enumerate(read_text_with_fallback(path).splitlines(), 1):
            if lineno <= self.skip_header:
                continue
            word = line.strip()
            if word and not is_checksum_line(word):
                words.append(word)
        return words

    def format_output(self, path: Path, words: list[str]) -> str:
        content = render_words(words)
        if not _checksum_trailer(path):
            return content
        return f"{content}{CHECKSUM_PREFIX}{checksum(content)}"


def _checksum_trailer(path: Path) -> bool:
    """True when the file already ends with a checksum of its own words."""
    try:
        text = read_text_with_fallback(path)
    except OSError, ValueError:
        return False
    pos = text.rfind(CHECKSUM_PREFIX)
    if pos < 0:
        return False
    content = text[:pos]
    stored = text[pos + len(CHECKSUM_PREFIX) :]
    return "\n" not in stored and stored == checksum(content)
