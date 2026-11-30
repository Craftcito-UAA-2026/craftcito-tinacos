# Python — Evidencia inicial por requisito

- **Estructura:** `app/` por capas, `scripts/`, `tests/`, entorno virtual (README raíz).
- **Manejo de errores:** `StockInsuficienteError`, `PedidoInvalidoError`, validaciones Pydantic, códigos HTTP y control de excepciones.
- **JSON y CSV:** scripts con `with` y pandas; backend usa Pydantic para JSON.
- **POO y SOLID:** `Producto` + `Tinaco`/`Accesorio` con herencia y polimorfismo; `ApiClient` Flutter separado de `AppState`.
- **Bases:** `psycopg` DB-API 2.0 con transacciones; `pymongo` en `scripts/dispatch_outbox.py`.
- **Tres gráficas:** `scripts/analyze_csv.py` genera ventas/producto, ventas/zona, minutos de entrega.
- **Proceso analítico:** limpieza de datos, cálculos y conclusión en `outputs/reporte/conclusion.txt`.
- **API REST:** FastAPI documentado en `/docs`; registro, login, productos, pedidos, seguimiento, evidencia y métricas.
- **Calidad:** pytest + cobertura, Ruff, Bandit, pip-audit en GitHub Actions.

**Pendiente:** completar cobertura >=60 % de servicios reales, más tests transaccionales con BD, documentación OpenAPI por operación, probar despliegue y revisar vulnerabilidades reales. Los scripts producen *datos sintéticos*, no métricas de ventas reales.
