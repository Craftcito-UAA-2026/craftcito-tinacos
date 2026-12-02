# Documentación de la API (OpenAPI)

`openapi.json` es el contrato de la API de Craftcito: 33 rutas, versión 0.2.0. En producción
`/docs` y `/openapi.json` están desactivados a propósito (`ENTORNO=produccion`), así que la
especificación se publica aquí como evidencia.

Para regenerarla después de cambiar la API (desde `backend/`):

```bash
python -c "import json; from app.main import app; open('../docs/api/openapi.json','w',encoding='utf-8').write(json.dumps(app.openapi(), ensure_ascii=False, indent=2) + '\n')"
```

Para consultarla con interfaz, levanta la API en local sin `ENTORNO=produccion` y abre
`http://localhost:8000/docs`.
