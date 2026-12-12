import argparse
import sys
from collections.abc import Callable
from pathlib import Path

from dicmerge import __version__
from dicmerge.config import DEFAULT_CONFIG_PATH
from dicmerge.core import Prepared, list_sources, prepare, write
from dicmerge.exceptions import ConfigError, DicmergeError
from dicmerge.report import report_path, write_report

_SHOW_CONFIG = object()


def main() -> None:
    parser = argparse.ArgumentParser(
        prog="dicmerge",
        description="Scan, merge, and write back custom user dictionaries",
        suggest_on_error=True,
    )
    parser.add_argument(
        "--version",
        action="version",
        version=f"dicmerge {__version__}",
        help="Show version",
    )
    parser.add_argument(
        "--list-sources",
        action="store_true",
        help="Show discovered source files",
    )
    parser.add_argument(
        "--config",
        nargs="?",
        type=Path,
        const=_SHOW_CONFIG,
        default=None,
        metavar="CONFIG",
        help="Set path to config file",
    )

    args = parser.parse_args()

    if args.config is _SHOW_CONFIG:
        print(f"Config path: {DEFAULT_CONFIG_PATH}")
        return

    report_lines: list[str] = []
    report_file = report_path()

    def say(line: str = "") -> None:
        report_lines.append(line)
        print(line)

    def save_report() -> None:
        if not write_report(report_file, report_lines):
            print(f"Warning: could not write report to {report_file}")

    try:
        if args.config is not None and not args.config.is_file():
            raise ConfigError(f"Config file not found: {args.config}")

        if args.list_sources:
            _print_sources(list_sources(args.config))
            return
        prepared = prepare(args.config)
    except DicmergeError as e:
        say(f"Error: {e}")
        say(f"Report: {report_file}")
        save_report()
        sys.exit(e.exit_code)

    _print_report(prepared, say)
    save_report()

    if not prepared["pending"]:
        say("\nNothing to write: output and sources are up to date.")
        say(f"Report: {report_file}")
        save_report()
        return

    if not _confirm_write():
        say("\nNothing written.")
        say(f"Report: {report_file}")
        save_report()
        return

    try:
        result = write(prepared, write_back=True)
    except DicmergeError as e:
        say(f"Error: {e}")
        say(f"Report: {report_file}")
        save_report()
        sys.exit(e.exit_code)

    say(f"\nWritten: {result['output_path']}")
    if result["write_back_stats"] or result["write_back_skipped"]:
        say("\nWrite-back:")
        for name, entries in sorted(result["write_back_stats"].items()):
            for filename, count in entries:
                say(f"  ✓ {name}: {filename} → {count} new words")
        for name in result["write_back_skipped"]:
            say(f"  ⚠ {name}: skipped, the app is running")
    say("\nDone.")
    say(f"Report: {report_file}")
    save_report()


def _confirm_write() -> bool:
    try:
        answer = input("Write changes? [y/N] ")
    except EOFError:
        print()
        return False
    return answer.strip().casefold() in {"y", "yes"}


def _print_report(prepared: Prepared, say: Callable[[str], None]) -> None:
    say("\nScanning:")
    for name, count in sorted(prepared["source_stats"].items()):
        failed = prepared["failed_stats"].get(name, 0)
        if failed:
            say(f"  ⚠ {name}: {failed} file(s) failed (see log)")
        elif count:
            say(f"  ✓ {name}: {count} words")
        elif prepared["discovered"].get(name):
            say(f"  ⚠ {name}: 0 words")
        else:
            say(f"  ⚠ {name}: not found")

    for warning in prepared["warnings"]:
        say(f"  ⚠ {warning}")

    say(
        f"\nTotal unique words: {len(prepared['output_words'])} "
        f"(from {prepared['total_raw']} raw, {prepared['total_filtered']} after filters)"
    )
    if prepared["pending"]:
        say(f"Output would be written to: {prepared['output_path']}")
    else:
        say(f"Output: {prepared['output_path']} (up to date)")

    rows = [
        (name, filename, count)
        for name, entries in prepared["write_back_preview"].items()
        for filename, count in entries
    ]
    if rows:
        say("\nWrite-back (nothing written yet):")
        for name, filename, count in sorted(rows):
            if count:
                say(f"  ✓ {name}: {filename} → {count} new words")
            else:
                say(f"  · {name}: {filename} → up to date")


def _print_sources(discovered: dict[str, list[Path]]) -> None:
    print("Discovered Sources")
    for name, files in sorted(discovered.items()):
        if files:
            print(f"  {name}:")
            for f in files:
                print(f"    {f}")
        else:
            print(f"  {name}: none found")
