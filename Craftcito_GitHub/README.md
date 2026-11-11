# Craftcito — Sistema de venta y distribución de tinacos

**Equipo 05 · Universidad Autónoma de Aguascalientes · Proyecto integrador 2026**

## Propósito
Prototipo multiplataforma (Android, web y escritorio nativo) para la venta y distribución de tinacos y productos hidráulicos. Incluye catálogo, inventario por sucursal, pedidos y simulación de seguimiento de entregas desde la perspectiva del cliente.

## Integrantes
- Luis Noé Carreto Gómez — backend Python/FastAPI (responsabilidad propuesta)
- Salvador Amézquita Aguiñaga — Ingeniería de Datos/PostgreSQL/MongoDB (propuesta)
- Omar Ali Hernández Montes — Flutter multiplataforma (propuesta)
- Uriel Octavio Rodea Esquivel — Seguridad (propuesta)

Las responsabilidades son **propuestas pendientes de validación por el equipo**. Todos participan en integración, pruebas y revisión.

## Arquitectura propuesta
Flutter (Android/web/escritorio) → API REST Python/FastAPI → PostgreSQL y MongoDB. Servicios ejecutables mediante Docker Compose. El diseño de datos considera fragmentación por zona/sucursal y replicación por fragmento. **La infraestructura todavía no está validada en ejecución**.

## Materias
Ingeniería de Datos I · Programación Python · Programación de Dispositivos Móviles · Seguridad en Sistemas de Cómputo I.

## Entregas
- 11/11/2026: propuesta y alcance.
- 18/11/2026: estructura y primeros avances.
- 27/11/2026: sistema en desarrollo e integración.
- 04/12/2026: sistema integrado y defensa.

## Organización de trabajo
- `main`: cambios revisados e integrados.
- Ramas `feature/`, `fix/`, `docs/` y `test/`.
- Cada tarea se registra como Issue con responsable, criterios de aceptación y fecha.
- Todo cambio a `main` requiere Pull Request y aprobación de **otro integrante**.
- Los cambios asistidos por IA se registran en `docs/BITACORA_IA.md` y en el commit (`IA: asistido` o `IA: generado y revisado`).

## Estructura prevista
`backend/` Python/FastAPI · `frontend/` Flutter · `database/` SQL y scripts · `docker/` configuración de servicios · `docs/` documentos y evidencia · `tests/` pruebas. La estructura se crea conforme al desarrollo y no debe confundirse con funcionalidades terminadas.

## Estado actual
Documentación de alcance y simulador HTML preliminar; pendientes implementación e integración. Consulte `docs/ENTREGAS.md` y `docs/DECISIONES.md`.

## Instalación y ejecución
**Pendiente**: se documentarán comandos reproducibles una vez que el equipo valide las configuraciones y contenedores. Nunca subir archivos `.env`, contraseñas, certificados privados ni datos personales reales.

## Enlaces
- Organización de GitHub autorizada por profesores: **pendiente de confirmar**.
- Repositorio: **agregar URL cuando sea creado**.

## Licencia
Sin licencia seleccionada por ahora. Definir con el equipo antes de publicar código externamente.
