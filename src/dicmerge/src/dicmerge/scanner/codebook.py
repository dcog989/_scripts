import json
import re
import tomllib
from pathlib import Path

from dicmerge.scanner.base import Scanner, is_checksum_line
from dicmerge.util import read_text_with_fallback

_WORDS_KEY = re.compile(r"(?m)^words[ \t]*=[ \t]*\[")


class CodebookScanner(Scanner):
    @classmethod
    def matches(cls, path: Path) -> bool:
        return path.name == "codebook.toml"

    def read(self, path: Path) -> list[str]:
        data = tomllib.loads(read_text_with_fallback(path))
        words = data.get("words", [])
        if not isinstance(words, list) or not all(isinstance(word, str) for word in words):
            raise ValueError(f"{path}: 'words' must be a list of strings")
        # drop checksum lines that earlier runs merged in as words
        return [word for word in words if not is_checksum_line(word)]

    def format_output(self, path: Path, words: list[str]) -> str:
        block = "words = [\n" + "".join(f"    {json.dumps(word)},\n" for word in words) + "]"
        text = read_text_with_fallback(path)
        match = _WORDS_KEY.search(text)
        if match is not None:
            end = _array_end(text, match.end() - 1)
            if end is None:
                raise ValueError(f"{path}: cannot find the end of the words array")
            return f"{text[: match.start()]}{block}{text[end + 1 :]}"
        separator = "" if text.endswith("\n") else "\n"
        return f"{text}{separator}{block}\n"


def _array_end(text: str, start: int) -> int | None:
    depth = 0
    i = start
    while i < len(text):
        char = text[i]
        if char == "#":
            newline = text.find("\n", i)
            if newline < 0:
                return None
            i = newline
        elif text.startswith('"""', i) or text.startswith("'''", i):
            quote = text[i : i + 3]
            i += 3
            while True:
                i = text.find(quote, i)
                if i < 0:
                    return None
                if quote == '"""' and text[i - 1] == "\\":
                    i += 1
                    continue
                i += 3
                break
        elif char in {'"', "'"}:
            quote = char
            i += 1
            while i < len(text) and text[i] != quote:
                i += 2 if quote == '"' and text[i] == "\\" else 1
            if i >= len(text):
                return None
            i += 1
        elif char == "[":
            depth += 1
            i += 1
        elif char == "]":
            depth -= 1
            if depth == 0:
                return i
            i += 1
        else:
            i += 1
    return None
