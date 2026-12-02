# Simulador de entregas

Repartidores **ficticios** que atienden **pedidos reales** en un mapa esquemático de
Aguascalientes. No hay GPS: las posiciones, rutas y velocidades son simuladas. Los
pedidos, existencias, sucursales y etapas de entrega sí son los de PostgreSQL.

## Arquitectura

```mermaid
flowchart LR
    subgraph Flutter[App Flutter · Android, web, Windows]
      C[Cliente: elige esquina, sigue al repartidor, ve su código]
      R[Repartidor: se conecta, acepta ofertas, navega, entrega con código]
      A[Admin: flota en vivo, indicadores, controles, bitácora]
    end
    subgraph API[FastAPI · una instancia]
      M[Motor del simulador<br/>hilo en segundo plano]
      E[/v1/sim/* · /v1/driver/sim/* · tracking.sim/]
    end
    C & R & A -- sondeo cada 1–1.5 s --> E
    E <--> M
    M -- sincroniza cada 2 s --> PG[(norte · centro · sur)]
    M -- cada etapa --> PG
    PG -- outbox --> MG[(MongoDB analítico)]
```

| Pieza | Archivo |
|---|---|
| Mapa: 49 cruces, 83 tramos, Dijkstra, calles cerradas, indicaciones de giro | `backend/app/simulacion/mapa.py` |
| Motor: despacho, ofertas, movimiento, etapas, código de entrega | `backend/app/simulacion/motor.py` |
| Acceso a los tres fragmentos y a usuarios en centro | `backend/app/simulacion/repositorio.py` |
| Endpoints y arranque (`SIM_ACTIVO=1`) | `backend/app/simulacion/rutas.py`, `backend/app/main.py` |
| Registro transaccional de pedidos y cancelación con reposición | `backend/app/pedidos.py` |
| Mapa animado en Flutter (cámara y motos suavizadas) | `mobile/craftcito_app/lib/sim/sim_map.dart` |
| Vistas cliente, repartidor y admin | `lib/sim/order_tracking_sim.dart`, `driver_sim.dart`, `admin_fleet.dart`, `delivery_picker.dart` |

## Flujo de un pedido

1. El cliente compra en la tienda y elige su **esquina de entrega** (una colonia o tocando el mapa). `POST /v1/orders` guarda el pedido, descuenta existencias con el trigger y crea la entrega con `destino_nodo` y un **código de 4 dígitos**, todo en una sola transacción del fragmento.
2. Cada 2 s el motor lee los pedidos recientes con entrega `sin_asignar`. Excluye la carga sintética (`cliente_usuario_id = 0`).
3. Lo ofrece al repartidor en línea más cercano a la sucursal: primero a los humanos y luego a los bots. Hay **20 s** para aceptar; si se rechaza o vence, pasa al siguiente.
4. Al aceptar: `entregas.estado = 'aceptado'`. El repartidor va a la sucursal, carga y sale (`recogido` → `en_ruta`) y llega a la esquina.
5. El repartidor escribe el código que le dicta el cliente. Si coincide: `entregas.estado = 'entregado'` y `pedidos.estado = 'entregado'`. Cada etapa genera un evento outbox que llega a MongoDB.
6. Mientras nadie lo acepta, el cliente puede **cancelar**. Se reponen las existencias y quedan registrados los movimientos de inventario.

## Endpoints

| Método y ruta | Quién | Para qué |
|---|---|---|
| `GET /v1/sim/mapa` | Público | Geometría del mapa (no contiene datos de clientes) |
| `GET /v1/sim/estado` | Público | Si el simulador está encendido |
| `GET /v1/sim/flota` | Admin/operador | Repartidores, pedidos, indicadores, bitácora y calles cerradas |
| `POST /v1/sim/control` | Admin | Generar pedido demo, cerrar o abrir calles, velocidad, bots y pedidos automáticos |
| `GET /v1/driver/sim` | Repartidor | Su posición, oferta (con cuenta regresiva) y trabajo con navegación |
| `POST /v1/driver/sim/conexion` · `oferta` · `entregar` · `auto` | Repartidor | Conectarse, aceptar o rechazar, entregar con código y aceptar automáticamente |
| `POST /v1/orders/{zona}/{id}/cancel` | Dueño del pedido | Cancelar antes de que lo acepten |
| `GET /v1/orders/{zona}/{id}/tracking` → `sim` | Dueño, staff o repartidor asignado | Repartidor, ruta, llegada estimada; el **código solo lo ve el dueño** |

## Datos

- **Migración** (`scripts/migrate_roles.py`, idempotente): `entregas.destino_nodo` (0–48) y `entregas.codigo_entrega` (`^[0-9]{4}$`), más un índice parcial de entregas activas.
- **Semilla**: 4 repartidores ficticios (`*@sim.craftcito.local`) y un cliente demo. Sus contraseñas son aleatorias y no se guardan, así que **no se puede iniciar sesión con ellas**.
- Los pedidos que genera el admin son **reales** (del cliente demo) y descuentan existencias.

## Seguridad

- El código de entrega se compara en tiempo constante (`hmac.compare_digest`) y solo se muestra al dueño del pedido.
- Cada ruta exige su rol: `require_driver`, `require_staff` o `require_admin`. Un cliente recibe 403 en los controles.
- La asignación es condicional (`WHERE repartidor_usuario_id IS NULL AND estado='sin_asignar'`). Si administración ya asignó el pedido a mano, el motor lo suelta: no hay doble asignación.

## Limitaciones conocidas

- El motor vive en memoria de **una sola instancia** de la API. Con varias réplicas habría varios motores; para producción se movería a un proceso único o a una cola.
- Si la API se reinicia, las posiciones se pierden. Los pedidos en curso con un bot se **reanudan** desde la sucursal; las etapas ya guardadas no se pierden.
- La velocidad (×30, ×60 o ×120) acelera el reloj simulado: un recorrido de 15 minutos simulados dura segundos reales.
- El mapa es esquemático. Las calles tienen nombres reales de Aguascalientes, pero la geometría y las distancias son ilustrativas (≈ 12 m por unidad).

## Pruebas

- `backend/tests/test_simulador.py`: 12 pruebas sin base de datos (rutas, calles cerradas, ofertas, rechazo y vencimiento, conflicto con asignación manual, reanudación, pedidos automáticos, base de datos caída).
- `backend/tests/test_simulador_integracion.py`: 3 pruebas contra los tres PostgreSQL efímeros. Cubren el flujo completo con el repositorio real: pedido con destino → oferta → aceptar → en ruta → código incorrecto (422) → correcto → entregado, además de la cancelación con reposición y los permisos.
