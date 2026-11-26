import csv
from pathlib import Path
from scripts.synthetic_csv import generate

def test_generador_reproducible(tmp_path: Path):
    a, b = tmp_path / "a.csv", tmp_path / "b.csv"
    generate(5, a)
    generate(5, b)
    assert a.read_bytes() == b.read_bytes()
    with a.open(newline="", encoding="utf-8") as f:
        assert len(list(csv.reader(f))) == 6
