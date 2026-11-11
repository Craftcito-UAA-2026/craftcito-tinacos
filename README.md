# Craftcito — Sistema de venta y distribución de tinacos

**Equipo 05 · Universidad Autónoma de Aguascalientes · Proyecto integrador 2026**

Aplicación académica para clientes y personal administrativo de una **distribuidora ficticia** de tinacos, bombas y accesorios hidráulicos. Incluye catálogo, inventario por sucursal, pedidos y seguimiento de entregas **simulado** desde la perspectiva del cliente.

## Integrantes
- Luis Noé Carreto Gómez
- Salvador Amézquita Aguiñaga
- Omar Ali Hernández Montes
- Uriel Octavio Rodea Esquivel

## Materias
Ingeniería de Datos I · Programación Python · Dispositivos Móviles · Seguridad en Sistemas de Cómputo I.

## Arquitectura propuesta
```text
Flutter Android / Web / Escritorio
             |
        API FastAPI
             |
   +---------+---------+
   |                   |
PostgreSQL          MongoDB
(transacciones)     (eventos/analítica)
```

**Fragmentación y replicación:** se evalúan tres fragmentos por zona (Norte/Centro/Sur), cada uno con primario y réplica PostgreSQL. La automatización de fallos requiere coordinación adicional. **No está implementada** todavía. Se propone aplicar una transacción única al confirmar pedidos para evitar vender dos veces el último tinaco.

**Extra:** simulador de movimiento de reparto sobre mapa con conductor ficticio, asignación simulada, semáforos y trayecto almacén → cliente. Existe un prototipo HTML independiente, pendiente de integrar a Flutter.

## Primera entrega — 11 de noviembre de 2026
- [Propuesta y alcance](docs/primera_entrega/PROPUESTA_Y_ALCANCE.md)
- [Estado real y pendientes de verificación](docs/primera_entrega/ESTADO_Y_VERIFICACION.md)
- [Carta de uso de IA, para revisión y firmas](docs/primera_entrega/CARTA_IA_PARA_FIRMAS.md)
- [Índice de Issues #1–#14](docs/ISSUES_INICIALES.md)
- [Bitácora IA](docs/bitacora_ia.md)
- [ADR-0001 de arquitectura propuesta](docs/decisiones/ADR-0001-arquitectura-propuesta.md)
- [Índice documental](docs/README.md)

## Calendario
| Hito | Fecha |
| --- | --- |
| Propuesta y alcance | 11 nov 2026 |
| Estructura y avances | 18 nov 2026 |
| Integración de componentes | 27 nov 2026 |
| Entrega final y defensa | 4 dic 2026 |

## Trabajo colaborativo
1. Crear Issue con responsable y criterios de aceptación.
2. Crear rama `feature/*`, `fix/*`, `docs/*` o `test/*`.
3. Hacer commits descriptivos; indicar `IA: asistido` cuando corresponda.
4. Abrir Pull Request con pruebas y vínculo a Issue.
5. Obtener revisión de otro integrante y después integrar a `main`.

## Uso de inteligencia artificial
ChatGPT y Claude pueden apoyar en documentación, código y análisis, pero el equipo debe revisar, probar y justificar cada decisión. El uso relevante se registra en la bitácora. La defensa final se realizará sin asistencia de IA.

## Estado de implementación
Este repositorio contiene **documentación preliminar** y organización inicial del trabajo. No debe interpretarse como prueba de que Flutter, FastAPI, replicación o seguridad avanzada ya estén desplegados.

**Repositorio oficial:** https://github.com/Craftcito-UAA-2026/craftcito-tinacos
