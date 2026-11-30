# Propuesta, contexto y alcance de Craftcito (Issue #1)

> Borrador técnico. **[EQUIPO]** revisar la redacción, pasarla a Word/PDF y firmar la carta de IA.

## Problema empresarial

Un distribuidor de tinacos y accesorios hidráulicos con tres sucursales (norte, centro y
sur de Aguascalientes) controla ventas e inventario en **hojas de cálculo separadas por
sucursal**. Esto provoca:

- **Registros duplicados.** El mismo cliente o pedido se captura en más de una hoja y no hay clave única que lo impida.
- **Inventario poco confiable.** Dos vendedores pueden vender el último tinaco al mismo tiempo porque la existencia no se descuenta de forma atómica.
- **Sin estadísticas.** No se sabe qué producto o zona vende más ni cuánto tarda una entrega, porque los datos están dispersos y en formatos distintos.
- **Sin seguimiento de entrega.** El cliente no sabe en qué etapa va su pedido.

## Propuesta

Craftcito es una plataforma de venta y entrega multiplataforma (Android, web y escritorio
Windows) sobre una base de datos **distribuida por zona**:

- Cada zona tiene su fragmento PostgreSQL con su inventario y sus pedidos. La compra descuenta existencias en una sola transacción, así que no se puede vender stock que no existe.
- Una API FastAPI centraliza autenticación, roles y reglas de negocio.
- MongoDB recibe los eventos de venta para analítica, sin cargar los nodos transaccionales.
- La app Flutter comparte el código entre plataformas y se adapta a cada una.

## Público objetivo y tipos de usuario

| Usuario | Qué hace | Cómo entra |
|---|---|---|
| Visitante | Explora el catálogo y los precios por zona | Tienda pública, sin sesión |
| Cliente | Compra, consulta su historial y el seguimiento | Se registra en la tienda |
| Repartidor **ficticio** | Ve sus entregas asignadas, avanza etapas y sube evidencia | Portal `/repartidores`; sin autorregistro, lo da de alta un admin |
| Operador / administrador | Ajusta inventario, ve métricas de las tres zonas y asigna entregas | Portal `/administracion` |

## Propósito y límites

**Operativo (funciona de verdad):** registro e inicio de sesión con Argon2 y JWT,
catálogo por zona, carrito persistente, compra transaccional con descuento de inventario,
historial, roles, ajuste de inventario, métricas, cifrado de evidencias, respaldos
firmados, replicación con elección de primario (laboratorio) y analítica con gráficas.

**Simulado (no es real y se dice siempre en la interfaz):**

- **Pago.** Se registra como `aprobado_simulado`; no se procesa dinero.
- **Repartidor.** Es ficticio (`repartidores.ficticio = TRUE` está forzado por un CHECK).
- **Recorrido y mapa.** Siguen una ruta fija de demostración (`backend/app/tracking.py`); no se lee GPS real.
- **Datos.** Clientes y pedidos son sintéticos; no se usan datos personales reales.

**Fuera de alcance:** facturación, pasarela de pago, rastreo GPS real y app iOS publicada.

## Presupuesto provisional

**[EQUIPO]** confirmar. Estimación para el periodo del curso (ago–dic 2026):

| Concepto | Opción | Costo estimado |
|---|---|---|
| Desarrollo y pruebas | Equipos de los integrantes y Docker Desktop | $0 |
| Repositorio, CI y tablero | GitHub (organización educativa) | $0 |
| Web pública | Vercel, plan gratuito | $0 |
| Nodo remoto Linux | VM con créditos de estudiante (p. ej. GitHub Student Pack) | $0 con créditos |
| Dominio propio (opcional) | `.com.mx` | ≈ $300–500 MXN/año |

## Uso de IA

Se usaron **ChatGPT** y **Claude** como asistentes. Cada uso se registra en
[`docs/BITACORA_IA.md`](../BITACORA_IA.md) con fecha, propósito, verificación humana y
commit. Los commits asistidos llevan la línea `IA: asistido` o `IA: generado y revisado`.
Todo cambio pasa por un Pull Request revisado por otro integrante.

**[EQUIPO]** La carta de uso de IA debe revisarse y llevar la **firma real de los cuatro
integrantes**. La IA no puede firmar ni decidir por el equipo.

## Repositorio oficial

<https://github.com/Craftcito-UAA-2026/craftcito-tinacos>

## Criterios de aceptación del Issue

- [ ] Documento Word/PDF revisado por el equipo — **[EQUIPO]**
- [x] Se distingue entre prototipo simulado y funciones operativas (sección *Propósito y límites*)
- [ ] Carta de IA revisada y firmada por los cuatro — **[EQUIPO]**
- [x] URL oficial del repositorio incluida
