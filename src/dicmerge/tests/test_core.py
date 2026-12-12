import hashlib
from pathlib import Path

import yaml

from dicmerge.core import _apply_filters, _should_skip_rws, prepare, run
from dicmerge.exceptions import NoSourcesError, OutputError, WriteBackError


def test_should_skip_rws(tmp_path: Path):
    assert _should_skip_rws("kde_sonnet", tmp_path / "foo.rws") is True
    assert _should_skip_rws("kde_sonnet", tmp_path / "foo.txt") is False


def test_run_output_failure_raises_output_error(tmp_path: Path, monkeypatch):
    import pytest

    config_path, src, _ = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\n", encoding="utf-8")

    def _fail_write(path, words):
        raise OSError("disk full")

    monkeypatch.setattr("dicmerge.core.write_words", _fail_write)

    with pytest.raises(OutputError):
        run(config_path=config_path)


def test_apply_filters_min_length():
    words = ["a", "ab", "abc"]
    result = _apply_filters(words, {"min_length": 2})
    assert result == ["ab", "abc"]


def test_apply_filters_max_length():
    words = ["a", "ab", "abc", "abcd"]
    result = _apply_filters(words, {"min_length": 1, "max_length": 3})
    assert result == ["a", "ab", "abc"]


def test_apply_filters_numbers_not_allowed():
    words = ["foo", "bar123", "baz"]
    result = _apply_filters(words, {"allow_numbers": False})
    assert result == ["foo", "baz"]


def test_apply_filters_numbers_allowed():
    words = ["foo", "bar123", "baz"]
    result = _apply_filters(words, {"allow_numbers": True})
    assert result == ["foo", "bar123", "baz"]


def test_apply_filters_exclude_pattern():
    words = ["foo", "bar", "baz123", "qux"]
    result = _apply_filters(
        words,
        {"exclude_patterns": [r"\d"]},
    )
    assert result == ["foo", "bar", "qux"]


def test_apply_filters_combined():
    words = ["a", "foo", "bar123", "toolongword", "baz", "42"]
    result = _apply_filters(
        words,
        {
            "min_length": 2,
            "max_length": 5,
            "allow_numbers": False,
            "exclude_patterns": [],
        },
    )
    assert result == ["foo", "baz"]


def _make_config(tmp_path: Path, output_pattern: str | None = None) -> tuple[Path, Path, Path]:
    src = tmp_path / "sources"
    out = tmp_path / "output"

    cfg = {
        "output": {
            "path": output_pattern or str(out / "combined.txt"),
            "sort": False,
        },
        "sources": {
            "firefox": {
                "enabled": True,
                "paths": [str(src / "firefox/*/persdict.dat")],
            },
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
        "write_back": {
            "create_backup": True,
            "backup_suffix": ".dicmerge.bak",
        },
        "filters": {
            "min_length": 1,
            "max_length": 100,
            "allow_numbers": True,
            "exclude_patterns": [],
        },
    }
    config_path = tmp_path / "config.yaml"
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")
    return config_path, src, out


def test_run_basic(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\nbaz\n", encoding="utf-8")

    result = run(config_path=config_path)

    assert result["source_stats"]["firefox"] == 3
    assert result["total_unique"] == 3
    assert (out / "combined.txt").exists()
    assert (out / "combined.txt").read_text(encoding="utf-8") == "foo\nbar\nbaz\n"


def test_run_merges_multiple_sources(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)
    (src / "firefox" / "default").mkdir(parents=True)
    (src / "firefox" / "default" / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["libreoffice"] = {
        "enabled": True,
        "paths": [str(src / "libreoffice/*.dic")],
    }
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")
    (src / "libreoffice").mkdir(parents=True)
    (src / "libreoffice" / "custom.dic").write_text(
        "OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nbar\nbaz\n",
        encoding="utf-8",
    )

    result = run(config_path=config_path)

    assert result["source_stats"]["firefox"] == 2
    assert result["source_stats"]["libreoffice"] == 2
    assert result["total_unique"] == 3


def test_run_deduplicates(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\nfoo\nBAR\n", encoding="utf-8")

    result = run(config_path=config_path)

    assert result["total_unique"] == 2
    assert result["total_raw"] == 4


def test_run_sorts_output(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("gamma\nAlpha\nbeta\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["output"]["sort"] = True
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    result = run(config_path=config_path)

    assert result["total_unique"] == 3
    assert (out / "combined.txt").read_text(encoding="utf-8") == "Alpha\nbeta\ngamma\n"


def test_run_dry_run_does_not_write(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")

    result = run(config_path=config_path, dry_run=True)

    assert result["total_unique"] == 2
    assert not (out / "combined.txt").exists()


def test_run_no_sources_raises_error(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)
    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["firefox"]["paths"] = [str(src / "nonexistent/*.dat")]
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    import pytest

    with pytest.raises(NoSourcesError):
        run(config_path=config_path)


def test_run_write_back_overwrites_files(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["libreoffice"] = {
        "enabled": True,
        "paths": [str(src / "libreoffice/*.dic")],
    }
    cfg["write_back"]["create_backup"] = False
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    lo_dir = src / "libreoffice"
    lo_dir.mkdir(parents=True)
    lo_file = lo_dir / "custom.dic"
    lo_file.write_text(
        "OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nbar\nbaz\n",
        encoding="utf-8",
    )

    result = run(config_path=config_path, write_back=True)

    assert result["write_back_stats"]["firefox"] == [("persdict.dat", 2)]
    assert result["write_back_stats"]["libreoffice"] == [("custom.dic", 1)]
    assert ff_file.read_text(encoding="utf-8") == "foo\nbar\nbaz\n"
    assert lo_file.read_text(encoding="utf-8") == (
        "OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nfoo\nbar\nbaz\n"
    )


def test_run_write_back_creates_backup(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["libreoffice"] = {
        "enabled": True,
        "paths": [str(src / "libreoffice/*.dic")],
    }
    cfg["write_back"]["create_backup"] = True
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    lo_dir = src / "libreoffice"
    lo_dir.mkdir(parents=True)
    lo_file = lo_dir / "custom.dic"
    lo_file.write_text(
        "OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nbar\n",
        encoding="utf-8",
    )

    run(config_path=config_path, write_back=True)

    assert (firefox_dir / "persdict.dat.dicmerge.bak").exists()
    assert (lo_dir / "custom.dic.dicmerge.bak").exists()
    assert (firefox_dir / "persdict.dat.dicmerge.bak").read_text(encoding="utf-8") == "foo\n"


def test_run_write_back_reports_new_word_count(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    result = run(config_path=config_path, write_back=True)

    assert result["write_back_stats"] == {"firefox": [("persdict.dat", 0)]}
    assert ff_file.read_text(encoding="utf-8") == "foo\n"


def test_run_write_back_refreshes_backup(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    run(config_path=config_path, write_back=True)
    assert (firefox_dir / "persdict.dat.dicmerge.bak").read_text(encoding="utf-8") == "foo\n"

    ff_file.write_text("foo\nbar\n", encoding="utf-8")
    run(config_path=config_path, write_back=True)
    assert (firefox_dir / "persdict.dat.dicmerge.bak").read_text(encoding="utf-8") == "foo\nbar\n"


def test_run_write_back_dry_run_reports_targets_without_writing(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\nbar\n", encoding="utf-8")

    result = run(config_path=config_path, write_back=True, dry_run=True)

    assert result["write_back_stats"] == {"firefox": [("persdict.dat", 0)]}
    assert ff_file.read_text(encoding="utf-8") == "foo\nbar\n"
    assert not (firefox_dir / "persdict.dat.dicmerge.bak").exists()


def test_run_write_back_backup_failure_raises_writeback_error(tmp_path: Path, monkeypatch):
    import shutil

    import pytest

    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\nbar\n", encoding="utf-8")

    def _fail_copy2(src_path, dst_path):
        raise OSError("backup failed")

    monkeypatch.setattr(shutil, "copy2", _fail_copy2)

    with pytest.raises(WriteBackError):
        run(config_path=config_path, write_back=True)


def test_run_write_back_skips_unreadable_source(tmp_path: Path, monkeypatch):
    from dicmerge.scanner.base import Scanner

    config_path, src, _ = _make_config(tmp_path)

    good_dir = src / "firefox" / "good"
    bad_dir = src / "firefox" / "bad"
    good_dir.mkdir(parents=True)
    bad_dir.mkdir(parents=True)
    good_file = good_dir / "persdict.dat"
    bad_file = bad_dir / "persdict.dat"
    good_file.write_text("foo\n", encoding="utf-8")
    bad_file.write_text("bar\n", encoding="utf-8")

    real_read = Scanner.read

    def _read(self, path):
        if path.parent.name == "bad":
            raise OSError("cannot read")
        return real_read(self, path)

    monkeypatch.setattr(Scanner, "read", _read)

    result = run(config_path=config_path, write_back=True)

    assert result["write_back_stats"] == {"firefox": [("persdict.dat", 0)]}
    assert bad_file.read_text(encoding="utf-8") == "bar\n"
    assert not (bad_dir / "persdict.dat.dicmerge.bak").exists()


def test_run_write_back_keeps_filtered_words(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("ok\nCOVID19\nx\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["write_back"]["create_backup"] = False
    cfg["filters"] = {
        "min_length": 2,
        "max_length": 64,
        "allow_numbers": False,
        "exclude_patterns": ["^[0-9]+$"],
    }
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    result = run(config_path=config_path, write_back=True)

    assert result["total_unique"] == 1
    assert (out / "combined.txt").read_text(encoding="utf-8") == "ok\n"
    assert ff_file.read_text(encoding="utf-8") == "ok\nCOVID19\nx\n"


def test_run_write_back_continues_after_one_failure(tmp_path: Path, monkeypatch):
    import pytest

    from dicmerge.output import write_text_atomic as real_write

    config_path, src, _ = _make_config(tmp_path)

    firefox_dir = src / "firefox" / "default"
    firefox_dir.mkdir(parents=True)
    ff_file = firefox_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    lo_dir = src / "libreoffice"
    lo_dir.mkdir(parents=True)
    lo_file = lo_dir / "custom.dic"
    lo_file.write_text("OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nbar\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["libreoffice"] = {"enabled": True, "paths": [str(lo_dir / "*.dic")]}
    cfg["write_back"]["create_backup"] = False
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    def _fail_firefox(path, content):
        if path.name == "persdict.dat":
            raise OSError("disk full")
        real_write(path, content)

    monkeypatch.setattr("dicmerge.core.write_text_atomic", _fail_firefox)

    with pytest.raises(WriteBackError, match="disk full"):
        run(config_path=config_path, write_back=True)

    assert lo_file.read_text(encoding="utf-8").endswith("foo\nbar\n")


def test_run_raises_when_no_readable_source(tmp_path: Path):
    import pytest

    config_path, src, out = _make_config(tmp_path)

    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_bytes("foo\n".encode("utf-16-le"))

    with pytest.raises(NoSourcesError):
        run(config_path=config_path)

    assert not (out / "combined.txt").exists()


def test_run_reports_failed_sources(tmp_path: Path, monkeypatch):
    from dicmerge.scanner.base import Scanner

    config_path, src, _ = _make_config(tmp_path)

    good = src / "firefox" / "good"
    bad = src / "firefox" / "bad"
    good.mkdir(parents=True)
    bad.mkdir(parents=True)
    (good / "persdict.dat").write_text("foo\n", encoding="utf-8")
    (bad / "persdict.dat").write_text("bar\n", encoding="utf-8")

    real_read = Scanner.read

    def _read(self, path):
        if path.parent.name == "bad":
            raise OSError("cannot read")
        return real_read(self, path)

    monkeypatch.setattr(Scanner, "read", _read)

    result = run(config_path=config_path)

    assert result["source_stats"]["firefox"] == 1
    assert result["failed_stats"]["firefox"] == 1


def test_prepare_pending_when_output_missing(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")

    assert prepare(config_path)["pending"] is True


def test_prepare_not_pending_when_timestamped_output_matches_latest_snapshot(tmp_path: Path):
    out = tmp_path / "output"
    out.mkdir()
    (out / "combined-20260101-000000.dic").write_text("foo\n", encoding="utf-8")
    (out / "combined-20260102-000000.dic").write_text("foo\nbar\n", encoding="utf-8")
    config_path, src, _ = _make_config(tmp_path, str(out / "combined-%Y%m%d-%H%M%S.dic"))
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")

    assert prepare(config_path)["pending"] is False


def test_prepare_pending_when_timestamped_output_differs_from_latest_snapshot(tmp_path: Path):
    out = tmp_path / "output"
    out.mkdir()
    (out / "combined-20260102-000000.dic").write_text("foo\n", encoding="utf-8")
    config_path, src, _ = _make_config(tmp_path, str(out / "combined-%Y%m%d-%H%M%S.dic"))
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")

    assert prepare(config_path)["pending"] is True


def test_prepare_pending_when_output_differs(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")
    out.mkdir()
    (out / "combined.txt").write_text("foo\n", encoding="utf-8")

    assert prepare(config_path)["pending"] is True


def test_prepare_not_pending_when_up_to_date(tmp_path: Path):
    config_path, src, out = _make_config(tmp_path)
    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\nbar\n", encoding="utf-8")
    out.mkdir()
    (out / "combined.txt").write_text("foo\nbar\n", encoding="utf-8")

    assert prepare(config_path)["pending"] is False


def test_run_warns_about_running_apps(tmp_path: Path, monkeypatch):
    config_path, src, _ = _make_config(tmp_path)

    d = src / "firefox" / "default"
    d.mkdir(parents=True)
    (d / "persdict.dat").write_text("foo\n", encoding="utf-8")

    monkeypatch.setattr("dicmerge.core._app_running", lambda _name: True)

    result = run(config_path=config_path)

    assert result["warnings"] == ["firefox is running; its dictionary is skipped during write-back"]


CHECKSUM_EMPTY = "d41d8cd98f00b204e9800998ecf8427e"


def test_run_write_back_keeps_checksum_out_of_other_sources(tmp_path: Path):
    config_path, src, _ = _make_config(tmp_path)

    ff_dir = src / "firefox" / "default"
    ff_dir.mkdir(parents=True)
    ff_file = ff_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["opencode"] = {
        "enabled": True,
        "paths": [str(src / "opencode" / "Custom Dictionary.txt")],
    }
    cfg["write_back"]["create_backup"] = False
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    oc_dir = src / "opencode"
    oc_dir.mkdir(parents=True)
    oc_file = oc_dir / "Custom Dictionary.txt"
    digest = hashlib.md5(b"bar\n", usedforsecurity=False).hexdigest()
    oc_file.write_text(f"bar\nchecksum_v1 = {digest}", encoding="utf-8")

    run(config_path=config_path, write_back=True)

    assert ff_file.read_text(encoding="utf-8") == "foo\nbar\n"
    words, _, checksum = oc_file.read_text(encoding="utf-8").rpartition("checksum_v1 = ")
    assert words == "foo\nbar\n"
    assert checksum == hashlib.md5(words.encode("utf-8"), usedforsecurity=False).hexdigest()


def test_run_write_back_skips_source_whose_app_is_running(tmp_path: Path, monkeypatch):
    config_path, src, _ = _make_config(tmp_path)

    ff_dir = src / "firefox" / "default"
    ff_dir.mkdir(parents=True)
    ff_file = ff_dir / "persdict.dat"
    ff_file.write_text("foo\n", encoding="utf-8")

    cfg = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    cfg["sources"]["libreoffice"] = {
        "enabled": True,
        "paths": [str(src / "libreoffice/*.dic")],
    }
    cfg["write_back"]["create_backup"] = False
    config_path.write_text(yaml.dump(cfg), encoding="utf-8")

    lo_dir = src / "libreoffice"
    lo_dir.mkdir(parents=True)
    lo_file = lo_dir / "custom.dic"
    lo_file.write_text("OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \nbar\n", encoding="utf-8")

    monkeypatch.setattr("dicmerge.core._app_running", lambda name: name == "firefox")

    result = run(config_path=config_path, write_back=True)

    assert result["write_back_skipped"] == ["firefox"]
    assert result["write_back_stats"] == {"libreoffice": [("custom.dic", 1)]}
    assert ff_file.read_text(encoding="utf-8") == "foo\n"
