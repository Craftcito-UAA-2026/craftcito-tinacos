# Evidencia: versión web (2026-11-29)

Capturas de la build web de producción (`flutter build web --release --dart-define=API_BASE_URL=/api`)
servida con las mismas cabeceras de seguridad (CSP, COOP, CORP) que el gateway, y conectada a la API real.

| Archivo | Vista | Ancho |
|---|---|---|
| `escritorio.png` | Portada pública | 1440 px |
| `tablet.png` | Portada pública | 820 px |
| `acceso_repartidor.png` | Acceso de repartidores (ruta `/#/repartidores`) | 1280 px |

Verificado además en el navegador integrado de la app de escritorio:
- A 375 px (teléfono) la portada ajusta los textos sin desbordarse.
- El catálogo carga los 719 productos de la zona Centro desde `/api`, y la CSP no bloquea ningún recurso.

**Pendiente (requiere al equipo):** capturas en Android físico y en la app nativa de Windows (`.exe`),
con navegación, compra y seguimiento.
