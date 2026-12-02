"""Comprueba (y con --apply corrige) que las promociones coincidan en las tres zonas.

La API ya lo hace sola cada minuto; este comando sirve para comprobarlo a mano o tras
restaurar el respaldo de una zona. Usa la cuenta de servicio de la API (sin DDL):

  docker compose exec api python -m scripts.promociones_alineacion           # solo revisa
  docker compose exec api python -m scripts.promociones_alineacion --apply   # corrige

Sale con 1 si queda algo sin alinear o alguna zona no respondió.
"""
import argparse
import json

from app.alineacion_promociones import revisar


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--apply", action="store_true", help="Copiar la versión vigente a las zonas atrasadas")
    resultado = revisar(aplicar=parser.parse_args(argv).apply)
    print(json.dumps(resultado, ensure_ascii=False, indent=2))
    print("PROMOCIONES ALINEADAS" if resultado["alineadas"] else "PROMOCIONES SIN ALINEAR")
    return 0 if resultado["alineadas"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
