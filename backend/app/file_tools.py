"""Archivos JSON/CSV con context managers y patrón try/except/else/finally."""
import csv
import json
from pathlib import Path
from typing import Any


class ArchivoInvalidoError(Exception):
    """Un archivo está ausente o es ilegible."""


def read_json(source: Path) -> dict[str, Any]:
    try:
        with source.open("r", encoding="utf-8") as stream:
            data = json.load(stream)
        if not isinstance(data, dict):
            raise ValueError("Se esperaba un objeto JSON")
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        raise ArchivoInvalidoError(str(exc)) from exc
    else:
        return data
    finally:
        # `with` ya cerró el archivo aunque se haya producido un error.
        pass


def write_json(target: Path, payload: dict[str, Any]) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("w", encoding="utf-8") as stream:
        json.dump(payload, stream, ensure_ascii=False, indent=2)


def read_csv(source: Path) -> list[dict[str, str]]:
    try:
        with source.open("r", newline="", encoding="utf-8") as stream:
            rows = list(csv.DictReader(stream))
    except (OSError, csv.Error) as exc:
        raise ArchivoInvalidoError(str(exc)) from exc
    else:
        return rows
    finally:
        pass


def write_csv(target: Path, headers: list[str], rows: list[dict[str, str]]) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=headers)
        writer.writeheader()
        writer.writerows(rows)
