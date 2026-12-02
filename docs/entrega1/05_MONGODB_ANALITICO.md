# MongoDB analítico y shard key candidata (Issue #5)

> MongoDB **no** guarda pedidos operativos: recibe una copia de los eventos de venta para
> analizarlos sin cargar los nodos PostgreSQL. **[EQUIPO]** elegir la shard key definitiva.

## Cómo llegan los datos

1. Al confirmar un pedido, la **misma transacción** inserta un evento en `eventos_outbox` del fragmento. Si el pedido se revierte, el evento también.
2. El worker `backend/scripts/dispatch_outbox.py` lee cada 10 s los eventos pendientes (`FOR UPDATE SKIP LOCKED`, lotes de 100) de las tres zonas.
3. Los copia a MongoDB con `upsert` por `event_id` (índice único) y marca `enviado_en`. Si el worker se cae a la mitad, reenviar no duplica nada (**idempotencia**).
4. Si MongoDB no responde, el worker registra el error y reintenta en el siguiente ciclo.

## Colecciones

| Base.colección | Contenido | Escribe |
|---|---|---|
| `craftcito_analytics.eventos` | Un documento por evento de venta | Worker de outbox |
| `craftcito_analytics.reportes_ventas` | Resumen de cada corrida del análisis (indicadores y conclusión) | `backend/scripts/analyze_system.py --mongo` |

> **Nombre unificado (Issue #18):** una sola base, `craftcito_analytics`, definida en
> `backend/app/config.py` (`mongo_db()`, ajustable con la variable `MONGO_DB`). Se eligió el
> nombre que ya usaba el worker porque sus eventos no se pueden regenerar (el outbox ya los
> marcó como enviados). Los resúmenes que estaban en `craftcito_analitica.reportes_ventas` se
> conservan donde están y se vuelven a generar en la base nueva con
> `python -m scripts.analyze_system --mongo` (la API no tiene credenciales de MongoDB: se ejecuta en un
> contenedor desechable, ver `docs/security/SEPARACION_CREDENCIALES.md` §4). **[EQUIPO]** ratificar el nombre.

### Documento de ejemplo (`eventos`)

```json
{
  "_id": {"$oid": "674a1f0c9e1b2a0012ab34cd"},
  "event_id": "0f7c2d1e-8a4b-4f6e-9c1d-2b3a4c5d6e7f",
  "type": "pedido_confirmado",
  "order_id": 15,
  "zone": "norte",
  "total": 4389.00,
  "simulated": true,
  "created_at": "2026-11-29T10:34:01.512+00:00"
}
```

El evento **no lleva datos personales** (ni nombre ni correo): solo el id del pedido, la
zona y el total.

**Propuesta para la siguiente versión:** agregar las líneas
(`items: [{producto_id, sku, cantidad, precio}]`) y `sucursal_id`. Así la analítica por
producto podría salir de MongoDB y no de PostgreSQL. Hoy `analyze_system.py` lee las
líneas desde las vistas de PostgreSQL.

## Consultas más frecuentes

| Pregunta analítica | Filtro / agrupación |
|---|---|
| Ventas por zona y por día | `zone` + rango de `created_at` |
| Ticket promedio por zona | `zone` |
| Historial de eventos de un pedido | `order_id` + `zone` |
| Ventas por producto (con la propuesta de `items`) | `$unwind items` y agrupar por `sku` |

Índices actuales: `{event_id: 1}` único y `{zone: 1, created_at: 1}`.

## Shard key candidata

| Candidata | Cardinalidad | Escrituras | Consultas por zona/fecha | Eventos del mismo pedido |
|---|---|---|---|---|
| `{order_id: "hashed"}` | Alta | Se reparten parejo | **Scatter-gather**: consulta todos los shards | ⚠️ El `order_id` se repite entre zonas (el 15 de norte ≠ el 15 de sur), así que el hash los mezcla. Solo se reúnen bien si la clave incluye la zona |
| `{zone: 1, created_at: 1}` | **Baja** (3 valores de zona) | Toda escritura nueva cae al final del rango: shard "caliente" | Excelente: va a un solo shard | Bien, si se filtra por zona |
| **`{zone: 1, order_id: "hashed"}`** (propuesta) | Alta | Se reparten dentro de cada zona | Buena: el filtro por zona dirige la consulta a los shards de esa zona | Bien: zona + pedido identifican el evento de forma única |

**Propuesta: `{zone: 1, order_id: "hashed"}`**, una clave compuesta con hash (MongoDB ≥ 4.4).

- **Ventajas.** Respeta la misma fragmentación por zona que PostgreSQL, permite ubicar los datos de cada zona en su región (*zone sharding*) y reparte la carga de escritura.
- **Desventajas.** Los rangos de fecha *dentro* de una zona siguen consultando varios shards de esa zona. Además, solo hay tres zonas, lo que limita el reparto si una zona domina las ventas: en la carga sintética, centro tiene el 45 %.
- **Alternativa.** Si los reportes por fecha dominan, usar `{zone: 1, created_at: 1}` con *pre-splitting* y aceptar el shard caliente.

> **Estado real:** MongoDB corre en **un solo contenedor**, sin sharding ni replica set.
> Esta sección justifica la clave; no afirma que el cluster exista.

## Indicadores de análisis

Implementados en `backend/scripts/analyze_system.py`, con evidencia en `docs/evidencias/analisis/`:

| Indicador | Resultado de la última corrida (157 701 líneas sintéticas, 2026-11-29) |
|---|---|
| Importe vendido por zona | centro $120.5 M · norte $79.7 M · sur $66.3 M (`ventas_por_zona.png`) |
| Productos más vendidos por unidades (top 15) | `ventas_por_producto.png` |
| Importe vendido por mes | `ventas_por_mes.png` |
| **Tiempo medio de entrega simulado** | centro 58 min · norte 77 min · sur 95 min (`tiempo_entrega_por_zona.png`) |
| Productos en escasez (≤ 5 unidades) | 31 |
| Importe total | $266.5 M |

Los tiempos de entrega son **simulados**. El cargador asigna a cada pedido entregado un
tiempo aleatorio dentro de un rango por zona (`MINUTOS_ENTREGA`); no provienen de
entregas reales.

## Criterios de aceptación del Issue

- [x] Colección y ejemplo de documento propuestos
- [x] Shard key candidata con cardinalidad y patrón de acceso justificados — **[EQUIPO]** elegir
- [x] Ventajas, desventajas y alternativas registradas
- [x] Indicadores de análisis identificados
