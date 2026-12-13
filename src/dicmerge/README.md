# dicmerge

Scan multiple applications for custom user dictionaries, merge them into a single wordlist, and optionally write new words back to each source.

Part of the [`_scripts`](../../README.md) collection.

## Install

```sh
uv tool install ./src/dicmerge    # from the repository root
```

## Usage

```sh
dicmerge                      # Preview, then ask to write output and all sources
dicmerge --list-sources       # Show discovered dictionary files
dicmerge --version            # Show version
```

`dicmerge` scans, prints the preview, then asks `Write changes? [y/N]`; Enter or `n` writes nothing. Answering `y` writes the combined wordlist and overwrites every source dictionary (each gets a `.dicmerge.bak` copy first). When every source and the newest snapshot at the output path already match the merged wordlist, it reports nothing to write and skips the prompt.

On first run, `~/.config/dicmerge/config.yaml` is created automatically with default settings.

Each run also writes the report to `~/dicmerge/dicmerge-<timestamp>.log`.

## Sources

| Source      | Path(s)                                                                                                                                           |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Codebook    | `~/.config/codebook/codebook.toml`                                                                                                                |
| Firefox     | `~/.mozilla/firefox/*/persdict.dat`, `~/.config/mozilla/firefox/*/persdict.dat`, `~/.var/app/org.mozilla.firefox/.mozilla/firefox/*/persdict.dat` |
| Thunderbird | `~/.thunderbird/*/persdict.dat`                                                                                                                   |
| Obsidian    | `~/Documents/Obsidian/*/*.dic`, `~/.config/obsidian/Custom Dictionary.txt`                                                                        |
| LibreOffice | `~/.config/libreoffice/4/user/wordbook/*.dic`                                                                                                     |
| Joto        | `~/.local/share/com.joto.editor/custom-spelling.dic`                                                                                              |
| OpenCode    | `~/.config/ai.opencode.desktop/Custom Dictionary.txt`                                                                                             |
| KDE Sonnet  | `~/.hunspell_<LANG>` (falls back to `~/.hunspell_*`)                                                                                              |
| Vim/Neovim  | `~/.vim/spell/*.add`, `~/.config/nvim/spell/*.add`                                                                                                |
| Gedit       | `~/.local/share/gedit/spellcheck/words`                                                                                                           |

Custom sources can be added under `custom_sources` in the config file; they accept the same `paths` and `recursive` keys as built-in sources.

## Output

Written to `~/dicmerge/combined-<timestamp>.dic` (configurable under `output`): one word per line, deduplicated case-insensitively, sorted, UTF-8. The path supports `strftime` tokens, so each run that changes something gets its own file; the default is `~/dicmerge/combined-%Y%m%d-%H%M%S.dic`.

## Write-back

`dicmerge` runs in two phases: preview, then write on confirmation. Each source file is backed up with a `.dicmerge.bak` suffix before it is overwritten.

Filters (`min_length`, `max_length`, `allow_numbers`, `exclude_patterns`) apply to the output file only. Write-back always keeps every scanned word, so filtered words are never deleted from a source. If a dictionary app is running, the preview warns you and that source is skipped during write-back: the app holds its words in memory and would save over the file.

Chromium-based dictionaries (Obsidian, OpenCode) end with a `checksum_v1 = <md5>` line. It is never treated as a word, and write-back recomputes it for the merged list; the app discards the whole dictionary when the checksum does not match.

---

## Development

Run from this directory:

```sh
just init                    # Create/refresh the dev environment
uv tool upgrade --all        # global uv-installed tools
uv tool upgrade dicmerge     # just dicmerge
just update && uv sync       # this project's Python deps (run in src/dicmerge)
just run                     # Run from source
just lint                    # Lint
just format .                # Format
just lint                    # Type check
just test                    # Test
uv clean                     # Clean build artifacts
```

## License

MIT. See the repository [`LICENSE`](../../LICENSE).
