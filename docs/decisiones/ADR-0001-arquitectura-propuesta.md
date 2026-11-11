# ADR-0001 — Fragmentación por zona y replicación física

**Estado:** propuesta para discusión y aprobación del equipo.  
**Fecha de elaboración:** 11 de noviembre de 2026.

## Contexto
El negocio hipotético tiene sucursales/zonas Norte, Centro y Sur. El inventario y los pedidos deben guardar consistencia, especialmente ante dos clientes que compren el último tinaco.

## Alternativas
1. **A: tres fragmentos físicos (N/C/S), cada uno con primario y réplica:** seis instancias de datos, más coordinación necesaria para failover seguro. Ofrece localidad de pedidos e inventario, pero eleva el costo operativo.
2. **B: un primario y dos réplicas, con particiones lógicas en el primario:** más simple de administrar, pero no proporciona fragmentación física independiente y puede no satisfacer las expectativas de distribución.

## Propuesta preferida
**A**, bajo revisión académica y técnica. Usar `zona_id` como criterio de fragmentación y vincular cada `sucursal_id` exactamente a una zona. El directorio resolverá zona/sucursal hacia el primario correcto.

## Consistencia y CAP
Se propone consistencia transaccional fuerte para inventario y confirmación de pedidos, aceptando indisponibilidad temporal de escrituras cuando no se pueda evitar split-brain. Replicación síncrona **evaluada**, no configurada todavía. El catálogo y los eventos de analítica pueden tolerar propagación eventual conforme a su contrato funcional.

## Riesgos y validaciones pendientes
- Coordinación/quórum y promoción segura de primario en cada fragmento.
- Datos por zona y pruebas de partición de red.
- Carga y monitoreo con ~100 mil registros sintéticos.
- Contrastar tiempo, recursos y rúbrica con la alternativa B.
- Aprobar el ADR mediante revisión de equipo.

**No afirmar** que el diseño fue implementado o ratificado hasta tener evidencias.