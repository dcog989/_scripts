import hashlib
from pathlib import Path

import pytest

from dicmerge.scanner.base import Scanner
from dicmerge.scanner.codebook import CodebookScanner
from dicmerge.scanner.libreoffice import LibreOfficeScanner


def test_plaintext_read(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_text("foo\nbar\nbaz\n", encoding="utf-8")
    scanner = Scanner()
    assert scanner.read(f) == ["foo", "bar", "baz"]


def test_plaintext_read_strips_whitespace(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_text("  foo  \n\tbar\t\n", encoding="utf-8")
    scanner = Scanner()
    assert scanner.read(f) == ["foo", "bar"]


def test_plaintext_read_skips_empty_lines(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_text("foo\n\n\nbar\n", encoding="utf-8")
    scanner = Scanner()
    assert scanner.read(f) == ["foo", "bar"]


def test_plaintext_read_keeps_digit_first_line(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_text("12345\nfoo\nbar\n", encoding="utf-8")
    scanner = Scanner()
    assert scanner.read(f) == ["12345", "foo", "bar"]


def test_plaintext_read_keeps_non_digit_first_line(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_text("foo\nbar\nbaz\n", encoding="utf-8")
    scanner = Scanner()
    assert scanner.read(f) == ["foo", "bar", "baz"]


def test_plaintext_read_latin1_fallback(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_bytes("café\n".encode("latin1"))
    scanner = Scanner()
    assert scanner.read(f) == ["café"]


HEADER = "OOoUserDict1\nlang: en-US\ntype: positive\nreplacement: \n"


def test_libreoffice_read_basic(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text(HEADER + "foo\nbar\nbaz\n", encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == ["foo", "bar", "baz"]


def test_libreoffice_read_skips_header(tmp_path: Path):
    f = tmp_path / "custom.dic"
    lines = "OOoUserDict1\nsome_header_word\ntype: positive\nreplacement: \nactual_word\n"
    f.write_text(lines, encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == ["actual_word"]


def test_libreoffice_read_less_than_4_lines(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text("line1\nline2\n", encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == []


def test_libreoffice_read_exactly_4_lines(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text(HEADER, encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == []


def test_libreoffice_read_empty_file(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text("", encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == []


def test_libreoffice_read_skips_empty_lines_after_header(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text(HEADER + "foo\n\n\nbar\n", encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == ["foo", "bar"]


def test_libreoffice_read_strips_whitespace(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text(HEADER + "  foo  \n\tbar\t\n", encoding="utf-8")
    scanner = LibreOfficeScanner()
    assert scanner.read(f) == ["foo", "bar"]


def test_libreoffice_matches_header_line(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text(HEADER + "foo\n", encoding="utf-8")
    assert LibreOfficeScanner.matches(f) is True


def test_libreoffice_does_not_match_plain_word_list(tmp_path: Path):
    f = tmp_path / "words.dic"
    f.write_text("foo\nbar\n", encoding="utf-8")
    assert LibreOfficeScanner.matches(f) is False


def test_libreoffice_does_not_match_undecodable_file(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_bytes("foo\n".encode("utf-16-le"))
    assert LibreOfficeScanner.matches(f) is False


CODEBOOK = 'dictionaries = [\n    "en_us",\n    "en_gb",\n]\nwords = [\n    "foo",\n    "bar",\n]\n'


def test_codebook_matches_filename(tmp_path: Path):
    assert CodebookScanner.matches(tmp_path / "codebook.toml") is True
    assert CodebookScanner.matches(tmp_path / "other.toml") is False


def test_codebook_read_returns_words_only(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text(CODEBOOK, encoding="utf-8")
    assert CodebookScanner().read(f) == ["foo", "bar"]


def test_codebook_read_missing_words_key(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text('dictionaries = ["en_us"]\n', encoding="utf-8")
    assert CodebookScanner().read(f) == []


def test_codebook_read_rejects_non_string_words(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text("words = [1, 2]\n", encoding="utf-8")
    with pytest.raises(ValueError, match="list of strings"):
        CodebookScanner().read(f)


def test_codebook_format_output_preserves_dictionaries(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text(CODEBOOK, encoding="utf-8")
    rendered = CodebookScanner().format_output(f, ["bar", "foo"])
    assert rendered == 'dictionaries = [\n    "en_us",\n    "en_gb",\n]\nwords = [\n    "bar",\n    "foo",\n]\n'


def test_codebook_format_output_preserves_unknown_keys_and_comments(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    original = "# keep me\n[settings]\ncase_sensitive = true\n\n" + CODEBOOK
    f.write_text(original, encoding="utf-8")

    rendered = CodebookScanner().format_output(f, ["baz"])

    assert "# keep me" in rendered
    assert "[settings]\ncase_sensitive = true" in rendered
    assert 'words = [\n    "baz",\n]' in rendered


def test_codebook_format_output_replaces_inline_words_array(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text('words = []\ndictionaries = ["en_us"]\n', encoding="utf-8")

    rendered = CodebookScanner().format_output(f, ["baz"])

    assert rendered == 'words = [\n    "baz",\n]\ndictionaries = ["en_us"]\n'


def test_codebook_format_output_replaces_array_with_indented_close(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text('words = [\n    "foo"]\ndictionaries = ["en_us"]\n', encoding="utf-8")

    rendered = CodebookScanner().format_output(f, ["baz"])

    assert rendered == 'words = [\n    "baz",\n]\ndictionaries = ["en_us"]\n'


def test_codebook_format_output_ignores_bracket_inside_word(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text('words = ["a]b", "c"]\n', encoding="utf-8")

    rendered = CodebookScanner().format_output(f, ["baz"])

    assert rendered == 'words = [\n    "baz",\n]\n'


@pytest.mark.parametrize(
    "original",
    [
        'words = [\n    "foo", # ]\n]\n',
        'words = [\n    """a]b""",\n]\n',
        "words = ['a]b']\n",
    ],
)
def test_codebook_format_output_ignores_brackets_in_strings_and_comments(tmp_path: Path, original: str):
    f = tmp_path / "codebook.toml"
    f.write_text(original, encoding="utf-8")

    rendered = CodebookScanner().format_output(f, ["baz"])

    assert rendered == 'words = [\n    "baz",\n]\n'


def test_scanner_read_strips_utf8_bom(tmp_path: Path):
    f = tmp_path / "dict.txt"
    f.write_bytes(b"\xef\xbb\xbfcaf\xc3\xa9\n")

    assert Scanner().read(f) == ["café"]


def test_libreoffice_handles_utf8_bom(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_bytes(b"\xef\xbb\xbf" + HEADER.encode("utf-8") + b"Haus\n")

    assert LibreOfficeScanner.matches(f) is True
    assert LibreOfficeScanner().read(f) == ["Haus"]


def test_libreoffice_format_output_preserves_header(tmp_path: Path):
    f = tmp_path / "custom.dic"
    f.write_text("OOoUserDict1\nlang: de-DE\ntype: positive\nreplacement: \nHaus\n", encoding="utf-8")

    rendered = LibreOfficeScanner().format_output(f, ["Haus", "Baum"])

    assert rendered == "OOoUserDict1\nlang: de-DE\ntype: positive\nreplacement: \nHaus\nBaum\n"


CHECKSUM_EMPTY = "d41d8cd98f00b204e9800998ecf8427e"


def test_plaintext_read_skips_checksum_line(tmp_path: Path):
    f = tmp_path / "Custom Dictionary.txt"
    f.write_text(f"foo\nbar\nchecksum_v1 = {CHECKSUM_EMPTY}", encoding="utf-8")

    assert Scanner().read(f) == ["foo", "bar"]


def test_plaintext_read_drops_checksum_merged_as_a_word(tmp_path: Path):
    f = tmp_path / "persdict.dat"
    f.write_text("foo\nchecksum_v1 = 7d8cd7a58f48fdb49d576e47e6fc7e8e\nbar\n", encoding="utf-8")

    assert Scanner().read(f) == ["foo", "bar"]


def test_plaintext_format_output_keeps_checksum_trailer(tmp_path: Path):
    f = tmp_path / "Custom Dictionary.txt"
    f.write_text(f"old\nchecksum_v1 = {hashlib.md5(b'old\n', usedforsecurity=False).hexdigest()}", encoding="utf-8")

    content = Scanner().format_output(f, ["foo", "bar"])

    digest = hashlib.md5(b"foo\nbar\n", usedforsecurity=False).hexdigest()
    assert content == f"foo\nbar\nchecksum_v1 = {digest}"


def test_plaintext_format_output_plain_when_checksum_is_stale(tmp_path: Path):
    f = tmp_path / "persdict.dat"
    f.write_text(f"foo\nchecksum_v1 = {CHECKSUM_EMPTY}", encoding="utf-8")

    assert Scanner().format_output(f, ["foo", "bar"]) == "foo\nbar\n"


def test_plaintext_format_output_writes_no_checksum_for_plain_file(tmp_path: Path):
    f = tmp_path / "persdict.dat"
    f.write_text("foo\n", encoding="utf-8")

    assert Scanner().format_output(f, ["foo", "bar"]) == "foo\nbar\n"


def test_codebook_read_drops_checksum_merged_as_a_word(tmp_path: Path):
    f = tmp_path / "codebook.toml"
    f.write_text(
        f'words = [\n    "foo",\n    "checksum_v1 = {CHECKSUM_EMPTY}",\n]\n',
        encoding="utf-8",
    )

    assert CodebookScanner().read(f) == ["foo"]
