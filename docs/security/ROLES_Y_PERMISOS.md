# Roles y entregas simuladas — Craftcito

## Accesos implementados

| Rol | Qué puede hacer | Qué no puede hacer |
| --- | --- | --- |
| Visitante | Consultar el catálogo | Ver pedidos privados, confirmar compras |
| Cliente (`cliente`) | Registrarse, comprar, consultar sus pedidos y seguir su entrega | Ver pedidos de terceros, crear repartidores, asignar entregas |
| Repartidor (`repartidor`) | Iniciar sesión, consultar **solo** entregas asignadas, avanzar etapas y adjuntar evidencia fotográfica | Crear pedidos, acceder a cuentas y ventas generales, modificar asignaciones |
| Administrador (`admin`) | Ver resumen de usuarios y pedidos de **las tres zonas**, consultar catálogo, crear repartidores, asignar pedidos y consultar métricas | Comprar como cliente desde una cuenta privilegiada |
| Operador (`operador`) | Mantiene permisos existentes de ajuste de inventario y métricas; NO equivale a admin | Crear repartidores o asignar entregas |

Los permisos **se validan en FastAPI**, usando el rol vigente guardado en la BD del nodo Centro, no solo ocultando opciones en Flutter.

## Flujo completo

1. El cliente se registra desde Flutter. Siempre queda como `cliente`; el formulario público **no recibe un rol**.
2. Si no existe administrador, el responsable autorizado del equipo lo crea mediante el script local:
   ```powershell
   docker compose exec api python -m scripts.create_admin
   ```
   La contraseña se solicita de forma interactiva y se guarda como hash Argon2. Si ya se configuró `ADMIN_EMAIL` y `ADMIN_PASSWORD` en `.env` y la semilla creó esa cuenta, no hay que crear otra.
3. El administrador inicia sesión en Flutter y abre **Administración**.
4. Desde el botón **Crear repartidor** registra nombre, correo y contraseña inicial de una cuenta de reparto.
5. El cliente compra un producto. El pedido se confirma, se descuenta el stock y su entrega comienza como `sin_asignar`.
6. En el panel, el admin asigna ese pedido a un repartidor.
7. El repartidor inicia sesión y visualiza **Mis entregas**. Avanza exactamente en orden:
   `asignado → aceptado → recogido → en_ruta → entregado`.
8. El cliente puede consultar el progreso y la representación del recorrido. **El mapa es una simulación de localizaciones y no tiene GPS real.**
9. El repartidor puede adjuntar una imagen de evidencia (máximo 2 MB). Un cliente no puede subir evidencia de entrega.
10. Al confirmar `entregado`, se marca también el pedido y se registra un evento en el outbox hacia MongoDB.

No se pueden saltar etapas. El backend comprueba la identidad del repartidor asignado antes de cada actualización. El admin puede asignar **solo pedidos aún no asignados**.

## Actualización local sin borrar datos

En la raíz del proyecto, con Docker Desktop iniciado:

```powershell
git status
git pull origin feature/base-integrador-4-materias
docker compose up -d --build api
docker compose ps
```

El servicio `migraciones` de Compose ejecuta, antes de que arranque la API, la migración **idempotente**
`python -m scripts.migrate_roles` y luego la semilla existente. Esto añade el rol `repartidor` y la columna `repartidor_usuario_id` a las tablas sin borrar pedidos ni inventarios previos. Los volúmenes se conservan.

Comprobar `http://localhost:8000/health` y la documentación interactiva en `http://localhost:8000/docs`.

En otra PowerShell:

```powershell
cd mobile/craftcito_app
flutter pub get
flutter analyze
flutter run -d chrome --web-port=8085 --dart-define=API_BASE_URL=http://localhost:8000
```

**No ejecutar `docker compose down -v`** ni compartir el `.env`, tokens o contraseñas.

## API nueva

- `GET /v1/auth/me` — perfil del usuario autenticado.
- `GET /v1/admin/overview` — resumen de usuarios, ventas simuladas, inventario y pedidos por zona.
- `GET /v1/admin/orders` — **últimos 50 pedidos por zona**, configurable `limit` hasta 100. No es un historial exhaustivo sin paginación.
- `GET /v1/admin/drivers` — repartidores creados.
- `POST /v1/admin/drivers` — alta de repartidor exclusivamente por administrador.
- `POST /v1/admin/orders/{zona}/{order_id}/assign` — asignación segura.
- `GET /v1/driver/orders` — hasta 100 entregas propias por zona.
- `POST /v1/driver/orders/{zona}/{order_id}/status` — siguiente estado válido.
- `POST /v1/orders/{zona}/{order_id}/evidence` — evidencia de entrega: repartidor asignado o admin.

## Límites actuales

- El recorrido, el repartidor y el proceso de entrega son una **simulación académica**. No existe localización real ni notificaciones móviles de despacho.
- Las cuentas antiguas siguen siendo clientes. Los registros `repartidores` con alias `SIM-001` se mantienen como históricos, pero las nuevas asignaciones utilizan `usuarios.id` del Centro.
- El catálogo de productos e inventario **no se modifica** con esta migración.
- Faltan mecanismos avanzados: auditoría completa de cambios de rol, desactivación de cuentas, recuperación de contraseñas, notificaciones y paginación global de pedidos.
- Las funciones deben validarse localmente con Flutter y PostgreSQL antes de marcar este incremento como verificado.
