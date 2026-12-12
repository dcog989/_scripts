import os
import re
import stat
from datetime import datetime
from pathlib import Path
from tempfile import NamedTemporaryFile

_DEFAULT_MODE = 0o644
# A strftime directive, including the optional flags and width: %Y, %-d, %02H.
_STRFTIME_DIRECTIVE = re.compile(r"%[-_0^#]*\d*[a-zA-Z%]")


def expand_output_path(pattern: str, now: datetime | None = None) -> Path:
    expanded = Path(pattern).expanduser()
    return Path((now or datetime.now()).strftime(str(expanded)))


def latest_output_match(pattern: str, path: Path) -> Path | None:
    """Most recent file the pattern has already written, or None when it has written none.

    A timestamped pattern names a new file on every run, so `path` itself never exists; fall back
    to its sibling snapshots and pick the newest, whose name sorts chronologically.
    """
    if path.exists():
        return path
    expanded = Path(pattern).expanduser()
    glob_name = _STRFTIME_DIRECTIVE.sub("*", expanded.name)
    if glob_name == expanded.name:
        return None
    matches = sorted(expanded.parent.glob(glob_name))
    return matches[-1] if matches else None


def render_words(words: list[str]) -> str:
    return "".join(f"{word}\n" for word in words)


def write_words(path: Path, words: list[str]) -> None:
    write_text_atomic(path, render_words(words))


def write_text_atomic(path: Path, content: str) -> None:
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else _DEFAULT_MODE
    tmp_path: Path | None = None
    try:
        with NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=path.parent,
            prefix=".dicmerge_",
            delete=False,
        ) as tmp:
            tmp_path = Path(tmp.name)
            tmp.write(content)
            tmp.flush()
            os.fsync(tmp.fileno())
        if tmp_path is None:
            raise RuntimeError("temporary file was not created")
        os.chmod(tmp_path, mode)
        tmp_path.move(path)
    except Exception:
        if tmp_path is not None:
            tmp_path.unlink(missing_ok=True)
        raise
