import os
import stat
from datetime import datetime
from pathlib import Path
from tempfile import NamedTemporaryFile

_DEFAULT_MODE = 0o644


def expand_output_path(pattern: str, now: datetime | None = None) -> Path:
    expanded = Path(pattern).expanduser()
    return Path((now or datetime.now()).strftime(str(expanded)))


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
