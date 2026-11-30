import pytest
from app.file_tools import ArchivoInvalidoError, read_csv, read_json, write_csv, write_json


def test_json_roundtrip(tmp_path):
    path = tmp_path / 'test.json'
    write_json(path, {'x': 4})
    assert read_json(path) == {'x': 4}


def test_json_invalido(tmp_path):
    with pytest.raises(ArchivoInvalidoError):
        read_json(tmp_path / 'missing.json')


def test_csv_roundtrip(tmp_path):
    path = tmp_path / 'test.csv'
    write_csv(path, ['sku'], [{'sku': 'TIN-1100'}])
    assert read_csv(path)[0]['sku'] == 'TIN-1100'
