import sys
from pathlib import Path

import pytest
import yaml

from dicmerge import __version__
from dicmerge.cli import main
from dicmerge.exceptions import ConfigError


@pytest.fixture(autouse=True)
def _report_dir(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr("dicmerge.report.REPORT_DIR", tmp_path / "reports")


def _write_config(tmp_path: Path, output_path: str | None = None) -> Path:
    cfg = {
        "output": {"path": output_path or str(tmp_path / "out" / "combined.txt"), "sort": False},
        "sources": {
            "firefox": {"enabled": True, "paths": [str(tmp_path / "src/*/persdict.dat")]},
            "codebook": {"enabled": False, "paths": []},
            "markdownrs": {"enabled": False, "paths": []},
            "opencode": {"enabled": False, "paths": []},
            "obsidian": {"enabled": False, "paths": []},
            "libreoffice": {"enabled": False, "paths": []},
            "kde_sonnet": {"enabled": False, "paths": []},
            "thunderbird": {"enabled": False, "paths": []},
            "vim": {"enabled": False, "paths": []},
            "gedit": {"enabled": False, "paths": []},
        },
        "custom_sources": [],
        "write_back": {"create_backup": True, "backup_suffix": ".dicmerge.bak"},
        "filters": {
            "min_length": 1,
            "max_length": 100,
            "allow_numbers": True,
            "exclude_patterns": [],
        },
    }
    config_path = tmp_path / "config.yaml"
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")
    return config_path


def test_cli_version(capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--version"])
    with pytest.raises(SystemExit) as exc:
        main()
    assert exc.value.code == 0
    assert capsys.readouterr().out.strip() == f"dicmerge {__version__}"


def test_cli_prints_default_config_path(capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config"])
    main()
    assert "Config path:" in capsys.readouterr().out


def test_cli_missing_config_exits_config_error(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(tmp_path / "nope.yaml")])
    with pytest.raises(SystemExit) as exc:
        main()
    assert exc.value.code == ConfigError.exit_code
    assert "Config file not found" in capsys.readouterr().out


def test_cli_config_directory_exits_config_error(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(tmp_path)])
    with pytest.raises(SystemExit) as exc:
        main()
    assert exc.value.code == ConfigError.exit_code
    assert "Config file not found" in capsys.readouterr().out


def test_cli_list_sources(tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch) -> None:
    config = _write_config(tmp_path)
    src = tmp_path / "src" / "default"
    src.mkdir(parents=True)
    (src / "persdict.dat").write_text("foo\n", encoding="utf-8")

    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config), "--list-sources"])
    main()

    out = capsys.readouterr().out
    assert "Discovered Sources" in out
    assert "firefox" in out


def _source(tmp_path: Path) -> None:
    src = tmp_path / "src" / "default"
    src.mkdir(parents=True)
    (src / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")


def test_cli_default_previews_then_declines(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path)
    _source(tmp_path)
    monkeypatch.setattr("builtins.input", lambda _prompt: "n")

    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "Output would be written to" in out
    assert "Nothing written." in out
    assert not (tmp_path / "out" / "combined.txt").exists()
    assert not (tmp_path / "src" / "default" / "persdict.dat.dicmerge.bak").exists()


def test_cli_default_previews_then_writes(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path)
    _source(tmp_path)
    monkeypatch.setattr("builtins.input", lambda _prompt: "y")

    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "Nothing written." not in out
    assert "Written:" in out
    assert (tmp_path / "out" / "combined.txt").read_text(encoding="utf-8") == "foo\nbar\n"
    assert (tmp_path / "src" / "default" / "persdict.dat.dicmerge.bak").exists()


def test_cli_skips_prompt_when_nothing_to_write(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path)
    _source(tmp_path)
    out_dir = tmp_path / "out"
    out_dir.mkdir()
    (out_dir / "combined.txt").write_text("foo\nbar\n", encoding="utf-8")

    def _unexpected(_prompt: str) -> str:
        raise AssertionError("prompted despite nothing to write")

    monkeypatch.setattr("builtins.input", _unexpected)
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "Nothing to write" in out
    assert "Nothing written." not in out
    assert "persdict.dat → up to date" in out
    assert not (tmp_path / "src" / "default" / "persdict.dat.dicmerge.bak").exists()


def test_cli_skips_prompt_when_timestamped_output_matches_latest_snapshot(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path, str(tmp_path / "out" / "combined-%Y%m%d-%H%M%S.txt"))
    _source(tmp_path)
    out_dir = tmp_path / "out"
    out_dir.mkdir()
    (out_dir / "combined-20260101-000000.txt").write_text("foo\nbar\n", encoding="utf-8")

    def _unexpected(_prompt: str) -> str:
        raise AssertionError("prompted despite an identical snapshot")

    monkeypatch.setattr("builtins.input", _unexpected)
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "Nothing to write" in out
    assert "up to date" in out


def test_cli_reports_empty_source_as_zero_words(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path)
    src = tmp_path / "src" / "default"
    src.mkdir(parents=True)
    (src / "persdict.dat").write_text("", encoding="utf-8")
    monkeypatch.setattr("builtins.input", lambda _prompt: "n")

    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "firefox: 0 words" in out
    assert "firefox: not found" not in out


def test_cli_writes_report(tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch) -> None:
    config = _write_config(tmp_path)
    _source(tmp_path)
    monkeypatch.setattr("builtins.input", lambda _prompt: "n")

    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    reports = sorted((tmp_path / "reports").glob("dicmerge-*.log"))
    assert len(reports) == 1
    text = reports[0].read_text(encoding="utf-8")
    assert "Scanning:" in text
    assert "firefox: 2 words" in text
    assert "Nothing written." in text
    assert f"Report: {reports[0]}" in capsys.readouterr().out


def test_cli_eof_writes_nothing(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], monkeypatch: pytest.MonkeyPatch
) -> None:
    config = _write_config(tmp_path)
    _source(tmp_path)

    def _eof(_prompt: str) -> str:
        raise EOFError

    monkeypatch.setattr("builtins.input", _eof)
    monkeypatch.setattr(sys, "argv", ["dicmerge", "--config", str(config)])
    main()

    out = capsys.readouterr().out
    assert "Nothing written." in out
    assert not (tmp_path / "out" / "combined.txt").exists()
