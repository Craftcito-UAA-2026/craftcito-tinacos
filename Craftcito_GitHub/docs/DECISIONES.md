# Registro de decisiones técnicas — Craftcito

**No confundir propuestas con decisiones aprobadas por el equipo.**

| ID | Tema | Alternativas | Propuesta actual | Estado | Evidencia necesaria |
|---|---|---|---|---|---|
| ADR-001 | Fragmentación relacional | A: 3 zonas × (primario + secundario); B: 1 primario + 2 réplicas con particiones locales | A como candidato | PENDIENTE VALIDACIÓN | Consultas por zona, costos, confirmación docente |
| ADR-002 | Consistencia / CAP | Síncrona vs asíncrona; disponibilidad durante particiones | Priorizar consistencia de inventario/pedidos | PENDIENTE | Pruebas transaccionales y de fallo |
| ADR-003 | Shard key MongoDB | `pedido_id` hashed u otras claves | `pedido_id` hashed como candidato para eventos | PENDIENTE | Cardinalidad, análisis de consultas y distribución por zona |
| ADR-004 | Datos por sucursal | Zona ↔ sucursal 1:1 o varias sucursales por zona | 1:1 en prototipo, sujeto a modelo | PENDIENTE | Relación entre tablas y ruta de consultas |
| ADR-005 | Elección de primario | Patroni/etcd, manual, otras alternativas | Sin herramienta definida | PENDIENTE | Diseño de consenso y prueba de partición |

## Formato para una decisión aprobada
**Fecha:** ...  **Responsables:** ...  **Contexto:** ...  **Alternativas:** ...  **Decisión tomada por el equipo:** ...  **Justificación propia:** ...  **Pruebas/evidencia:** ...
