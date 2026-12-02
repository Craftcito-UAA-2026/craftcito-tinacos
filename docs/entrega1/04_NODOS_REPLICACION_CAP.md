# Nodos distribuidos, replicación y postura CAP (Issue #4)

> Evalúa la **propuesta A**: tres fragmentos por zona, cada uno con primario y secundario
> (seis instancias PostgreSQL). **[EQUIPO]** La postura CAP es una propuesta: el equipo
> debe aceptarla o cambiarla y registrar la decisión.
> Detalle técnico y pruebas: [`docs/data/REPLICACION_Y_FAILOVER.md`](../data/REPLICACION_Y_FAILOVER.md).

## Diagrama: fragmentos y réplicas

```mermaid
flowchart LR
    API[FastAPI<br/>directorio por zona]
    ARB[Árbitro de failover<br/>sondeo cada 2 s]
    subgraph FN[Fragmento NORTE]
      N1[(pg_norte<br/>PRIMARIO)] -- WAL síncrono --> N2[(pg_norte_r<br/>SECUNDARIO)]
    end
    subgraph FC[Fragmento CENTRO + usuarios]
      C1[(pg_centro<br/>PRIMARIO)] -- WAL síncrono --> C2[(pg_centro_r<br/>SECUNDARIO)]
    end
    subgraph FS[Fragmento SUR]
      S1[(pg_sur<br/>PRIMARIO)] -- WAL síncrono --> S2[(pg_sur_r<br/>SECUNDARIO)]
    end
    API --> N1 & C1 & S1
    ARB -.vigila / promueve.-> FN & FC & FS
    N1 & C1 & S1 -- outbox --> W[Worker] --> M[(MongoDB analítico)]
```

**Fragmentos** (datos distintos) = las tres cajas. **Réplicas** (copias del mismo dato) =
el secundario dentro de cada caja. Una réplica no reparte la carga de escritura; solo
protege contra la pérdida de su primario.

## Tabla de nodos y funciones

| Nodo | Rol | Datos | Atiende | Estado actual |
|---|---|---|---|---|
| `pg_norte` | Primario | Fragmento norte | Lecturas y escrituras de norte | ✅ en `compose.yaml` |
| `pg_centro` | Primario | Fragmento centro + `usuarios` | Escrituras de centro y autenticación | ✅ en `compose.yaml` |
| `pg_sur` | Primario | Fragmento sur | Lecturas y escrituras de sur | ✅ en `compose.yaml` |
| Secundario por zona | Hot standby síncrono | Copia del primario | Lecturas opcionales; candidato a primario | ✅ probado en laboratorio con el fragmento centro (`infra/replicacion`) |
| Árbitro | Coordinador | Ninguno | Detecta caídas, elige y promueve, aísla al primario viejo | ✅ `backend/scripts/arbitro_failover.py` |
| MongoDB | Analítica | Eventos de venta | Reportes | ✅ un solo nodo |
| Nodo remoto | Host Linux por VPN | Un secundario | Demostrar distribución local-remota | ❌ pendiente (Issue #13) |

## Costos de la propuesta A

- **Seis instancias PostgreSQL**: el doble de RAM, disco y respaldos que sin réplicas. Medido con `docker stats` (2026-11-29), cada primario ocupa 39–47 MiB de RAM en reposo, así que seis instancias rondan 250–300 MiB.
- **Latencia de escritura**: con replicación síncrona, cada `COMMIT` espera a que el secundario confirme (un viaje de red extra). En la misma máquina es casi nulo; por VPN serán milisegundos.
- **Operación**: hace falta un árbitro, monitoreo y procedimientos de reincorporación.

## Postura CAP propuesta: **CP por fragmento**

En una partición de red no se puede tener a la vez consistencia (C) y disponibilidad
(A). Para inventario y pedidos se propone **priorizar consistencia**:

- **Por qué.** Vender dos veces el último tinaco o perder un pedido confirmado cuesta más que rechazar una compra durante unos segundos.
- **Cómo.** `synchronous_standby_names = 'ANY 1 (...)'`: un `COMMIT` solo se confirma cuando al menos un secundario lo tiene. Si el primario queda aislado, sus escrituras esperan en lugar de confirmarse.
- **Modelo de consistencia.** Es **fuerte dentro de cada fragmento**: transacciones ACID y lectura de lo confirmado en el primario. **Entre fragmentos y hacia MongoDB es eventual**: la analítica llega por outbox con reintentos.
- **Disponibilidad por zona.** Si cae el fragmento norte, centro y sur siguen vendiendo; solo norte deja de aceptar compras durante la conmutación (≈ 18 s medidos en laboratorio).

### Limitaciones

1. **El árbitro es un solo proceso.** Si se cae, no hay conmutación automática. No es consenso tipo Raft.
2. **Fencing.** Aislar al primario viejo (`default_transaction_read_only`) requiere que el árbitro lo alcance. La replicación síncrona evita, de todos modos, que ese nodo confirme escrituras.
3. **Directorio fijo.** La API todavía usa el host fijo por zona; falta que lea `primario_actual.json`.
4. **Catálogo copiado.** No se sincroniza automáticamente entre nodos.
5. **Un solo host.** Hoy todo corre en una máquina; la distribución real requiere el nodo remoto por VPN.

## Alternativa más simple (documentada)

| Opción | Descripción | Ventaja | Desventaja |
|---|---|---|---|
| **B. Tres fragmentos sin réplica + respaldos firmados** | Lo que corre en `compose.yaml` hoy, con `scripts/backup.sh` | Tres instancias, cero coordinación | Si un nodo se pierde, se pierde lo que haya ocurrido desde el último respaldo y la zona queda caída hasta restaurar |
| **C. Réplica asíncrona** | Igual que A pero sin espera síncrona | Escrituras sin latencia extra y sin bloqueo si cae el secundario | Puede perder las últimas transacciones al conmutar (postura AP) |
| **D. Patroni + etcd** | Consenso de tres miembros por fragmento | Failover robusto sin punto único | Más complejo para el laboratorio; es la opción para producción |

## Criterios de aceptación del Issue

- [x] Diagrama con fragmentos y réplicas diferenciados
- [x] Tabla de nodos y funciones
- [x] Postura CAP y modelo de consistencia explicitados con limitaciones — **[EQUIPO]** aceptar
- [x] Alternativa más simple documentada
