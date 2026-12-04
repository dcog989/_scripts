import os
import re
from pathlib import Path
from typing import Any, TypedDict, cast

import yaml

from dicmerge.exceptions import ConfigError

DEFAULT_CONFIG_PATH = Path("~/.config/dicmerge/config.yaml").expanduser()
_DATA_DIR = Path("~/dicmerge")
DATA_DIR = _DATA_DIR.expanduser()
DEFAULT_OUTPUT_PATH = str(_DATA_DIR / "combined-%Y%m%d-%H%M%S.dic")


class OutputConfig(TypedDict):
    path: str
    sort: bool


class SourceConfig(TypedDict, total=False):
    enabled: bool
    paths: list[str]
    recursive: bool


class CustomSourceConfig(TypedDict):
    name: str
    paths: list[str]
    enabled: bool
    recursive: bool


class WriteBackConfig(TypedDict):
    create_backup: bool
    backup_suffix: str


class FiltersConfig(TypedDict):
    min_length: int
    max_length: int
    allow_numbers: bool
    exclude_patterns: list[str]


class Config(TypedDict):
    output: OutputConfig
    sources: dict[str, SourceConfig]
    custom_sources: list[CustomSourceConfig]
    write_back: WriteBackConfig
    filters: FiltersConfig


def load_config(path: Path | None = None) -> Config:
    config_path = path or DEFAULT_CONFIG_PATH

    try:
        if not config_path.exists():
            default = _default_config()
            _write_config(config_path, default)
            return default
        raw = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    except (yaml.YAMLError, OSError, ValueError) as e:
        raise ConfigError(f"Failed to load config {config_path}: {e}") from e

    if not isinstance(raw, dict):
        msg = f"Config must be a mapping, got {type(raw).__name__}"
        raise ConfigError(msg)

    try:
        return _normalise(raw)
    except (TypeError, AttributeError, ValueError) as e:
        raise ConfigError(f"Invalid config {config_path}: {e}") from e


def _kde_sonnet_paths() -> list[str]:
    lang = os.environ.get("LANG", "").split(".")[0]
    if lang and lang not in ("C", "POSIX", ""):
        return [f"~/.hunspell_{lang}"]
    return ["~/.hunspell_*"]


def _default_config() -> Config:
    return {
        "output": {
            "path": DEFAULT_OUTPUT_PATH,
            "sort": True,
        },
        "sources": {
            "firefox": {
                "enabled": True,
                "paths": [
                    "~/.mozilla/firefox/*/persdict.dat",
                    "~/.config/mozilla/firefox/*/persdict.dat",
                    "~/.var/app/org.mozilla.firefox/.mozilla/firefox/*/persdict.dat",
                ],
            },
            "codebook": {
                "enabled": True,
                "paths": ["~/.config/codebook/codebook.toml"],
            },
            "obsidian": {
                "enabled": True,
                "paths": [
                    "~/Documents/Obsidian/*/*.dic",
                    "~/.config/obsidian/Custom Dictionary.txt",
                ],
                "recursive": True,
            },
            "libreoffice": {
                "enabled": True,
                "paths": ["~/.config/libreoffice/4/user/wordbook/*.dic"],
            },
            "markdownrs": {
                "enabled": True,
                "paths": ["~/.local/share/com.markdownrs.editor/custom-spelling.dic"],
            },
            "opencode": {
                "enabled": True,
                "paths": ["~/.config/ai.opencode.desktop/Custom Dictionary.txt"],
            },
            "kde_sonnet": {
                "enabled": True,
                "paths": _kde_sonnet_paths(),
            },
            "thunderbird": {
                "enabled": True,
                "paths": ["~/.thunderbird/*/persdict.dat"],
            },
            "vim": {
                "enabled": True,
                "paths": [
                    "~/.vim/spell/*.add",
                    "~/.config/nvim/spell/*.add",
                ],
            },
            "gedit": {
                "enabled": True,
                "paths": ["~/.local/share/gedit/spellcheck/words"],
            },
        },
        "custom_sources": [
            {"name": "custom", "paths": ["~/my_words.txt"], "enabled": False, "recursive": False},
        ],
        "write_back": {
            "create_backup": True,
            "backup_suffix": ".dicmerge.bak",
        },
        "filters": {
            "min_length": 2,
            "max_length": 64,
            "allow_numbers": False,
            "exclude_patterns": ["^[0-9]+$"],
        },
    }


def _write_config(path: Path, config: Config) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(yaml.dump(config, default_flow_style=False), encoding="utf-8")


def _require_bool(value: object, field: str) -> None:
    if not isinstance(value, bool):
        raise TypeError(f"{field} must be true or false")


def _require_str(value: object, field: str) -> None:
    if not isinstance(value, str):
        raise TypeError(f"{field} must be a string")


def _require_int(value: object, field: str) -> None:
    if not isinstance(value, int) or isinstance(value, bool):
        raise TypeError(f"{field} must be an integer")


def _require_str_list(value: object, field: str) -> None:
    if not isinstance(value, list) or not all(isinstance(item, str) for item in value):
        raise TypeError(f"{field} must be a list of strings")


def _normalise(raw: dict[str, Any]) -> Config:
    config = _default_config()

    if "output" in raw:
        output = raw["output"]
        if not isinstance(output, dict):
            raise TypeError("output must be a mapping")
        if "path" in output:
            _require_str(output["path"], "output.path")
        if "sort" in output:
            _require_bool(output["sort"], "output.sort")
        config["output"].update(cast(OutputConfig, output))
    if "sources" in raw:
        if not isinstance(raw["sources"], dict):
            raise TypeError("sources must be a mapping")
        for name, src_cfg in raw["sources"].items():
            if not isinstance(name, str) or not name:
                raise TypeError("source names must be non-empty strings")
            if not isinstance(src_cfg, dict):
                raise TypeError(f"source {name!r} must be a mapping")
            if name in config["sources"]:
                merged = cast(SourceConfig, {**config["sources"][name], **src_cfg})
            else:
                if "paths" not in src_cfg:
                    raise ValueError(f"source {name!r} needs a paths list")
                merged = cast(SourceConfig, src_cfg)
            if not isinstance(merged.get("enabled", True), bool):
                raise TypeError(f"source {name!r} enabled must be true or false")
            if not isinstance(merged.get("recursive", False), bool):
                raise TypeError(f"source {name!r} recursive must be true or false")
            _require_str_list(merged["paths"], f"source {name!r} paths")
            config["sources"][name] = merged
    if "custom_sources" in raw:
        custom_sources = raw["custom_sources"]
        if not isinstance(custom_sources, list):
            raise TypeError("custom_sources must be a list")
        for entry in custom_sources:
            if not isinstance(entry, dict) or "name" not in entry or "paths" not in entry:
                raise ValueError("each custom source needs a name and paths")
            _require_str(entry["name"], "custom source name")
            _require_str_list(entry["paths"], "custom source paths")
            if "enabled" in entry:
                _require_bool(entry["enabled"], "custom source enabled")
            if "recursive" in entry:
                _require_bool(entry["recursive"], "custom source recursive")
        config["custom_sources"] = custom_sources
    if "write_back" in raw:
        write_back = raw["write_back"]
        if not isinstance(write_back, dict):
            raise TypeError("write_back must be a mapping")
        if "create_backup" in write_back:
            _require_bool(write_back["create_backup"], "write_back.create_backup")
        if "backup_suffix" in write_back:
            _require_str(write_back["backup_suffix"], "write_back.backup_suffix")
        config["write_back"].update(cast(WriteBackConfig, write_back))
    if "filters" in raw:
        filters = raw["filters"]
        if not isinstance(filters, dict):
            raise TypeError("filters must be a mapping")
        for key in ("min_length", "max_length"):
            if key in filters:
                _require_int(filters[key], f"filters.{key}")
        if "allow_numbers" in filters:
            _require_bool(filters["allow_numbers"], "filters.allow_numbers")
        if "exclude_patterns" in filters:
            _require_str_list(filters["exclude_patterns"], "filters.exclude_patterns")
            for pattern in filters["exclude_patterns"]:
                try:
                    re.compile(pattern)
                except re.error as e:
                    raise ValueError(f"filters.exclude_patterns: invalid regex {pattern!r}: {e}") from e
        config["filters"].update(cast(FiltersConfig, filters))

    return config
