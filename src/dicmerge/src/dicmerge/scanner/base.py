from pathlib import Path

from dicmerge.output import render_words
from dicmerge.util import read_text_with_fallback


class Scanner:
    skip_header: int = 0

    def read(self, path: Path) -> list[str]:
        words: list[str] = []
        for lineno, line in enumerate(read_text_with_fallback(path).splitlines(), 1):
            if lineno <= self.skip_header:
                continue
            word = line.strip()
            if word:
                words.append(word)
        return words

    def format_output(self, path: Path, words: list[str]) -> str:
        return render_words(words)
