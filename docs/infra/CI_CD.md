# Estrategia de CI/CD

**Estado:** la integración continua (validación) está activa. El **despliegue automático NO está
activado** y no hay secretos configurados. Activarlo requiere autorización explícita del equipo.

## 1. Lo que ya corre en cada push y PR (sin secretos)

| Workflow | Qué valida |
|---|---|
| `Python CI` (`backend.yml`) | pytest con 3 PostgreSQL efímeros, cobertura ≥ 60 % (hoy 92 %), ruff, bandit y pip-audit |
| `Flutter CI` (`flutter.yml`) | `flutter analyze`, `flutter test`, build web release y **APK release** como artefacto |
| `Infra CI` (`infra.yml`, nuevo) | Compose local y de producción con valores ficticios (7 políticas `restart`, solo el gateway publica 80/443); nginx en contenedor (`scripts/validar_gateway.sh`: `nginx -t`, redirección por entorno, una sola HSTS, CORP, `no-store`, 404 en `robots.txt`); CSP de la plantilla de Vercel; ShellCheck de los scripts de operación; gitleaks sobre todo el historial |

Todos usan `permissions: contents: read` o los permisos por defecto y nunca reciben secretos. Pueden
correr sin riesgo en PR de forks.

## 2. Flujo propuesto

1. Rama `feature/*` o `fix/*` y PR hacia la rama de integración.
2. CI en verde (Python, Flutter, Infra).
3. **Revisión humana** de otro integrante (Salvador revisa a Luis y viceversa). Protección de rama en
   `main`: PR obligatorio, 1 aprobación, checks requeridos y sin *force push*.
4. Merge.
5. **Despliegue manual autorizado:**
   - **Backend:** una persona entra por WireGuard y ejecuta `scripts/actualizar_produccion.sh --aplicar`,
     que hace el respaldo previo, valida Compose, ejecuta el health check y sugiere el rollback.
   - **Web:** `preparar_vercel.sh` y `vercel deploy --prod` desde Windows o, si se autoriza, la plantilla
     `infra/cicd/despliegue-produccion.yml.plantilla`.
6. Verificación posterior con `scripts/verificar_cabeceras.sh` y la prueba de humo `scripts/smoke.ps1`.
7. Rollback según `docs/infra/OPERACION_PRODUCCION.md` §5.4.

## 3. Alternativas para automatizar el despliegue

| Opción | Cómo | Costo | Seguridad | Limitaciones | Recomendación |
|---|---|---|---|---|---|
| **A. Manual con scripts** (actual) | SSH por WireGuard + `actualizar_produccion.sh`; `vercel deploy` | $0 | Máxima: GitHub no tiene acceso a la VM | Depende de una persona; ~5 min | **Mantener para la entrega** |
| **B. Web con Actions + entorno protegido** | Plantilla: `workflow_dispatch` en `main`, environment `produccion` con revisores obligatorios y `VERCEL_TOKEN` solo en ese entorno | $0 (minutos gratis en repo público) | Buena: el token solo da acceso a Vercel; ningún PR de un fork llega a ese job | Rotar el token y darle vencimiento | Activar después de la entrega, si se autoriza |
| **C. Backend con runner autoalojado en la VM** | Runner en `vm-craftcito` | $0 | **Mala:** repositorio público; un PR podría ejecutar código en producción con acceso a Docker (equivale a root) | — | **Descartada** |
| **D. Backend con runner en una VM aislada** | VM pequeña aparte, dentro de WireGuard, sin datos, que solo ejecuta `workflow_dispatch` aprobados y entra a producción con una llave SSH restringida a `command="actualizar_produccion.sh"` | ~10–15 USD/mes (B1s) del crédito de Azure for Students | Aceptable si el runner es efímero y solo atiende al entorno protegido | Más infraestructura que mantener y endurecer | Solo si el proyecto continúa |
| **E. Backend desde runner de GitHub vía WireGuard** | El job levanta WireGuard con una llave de *peer* guardada como secreto y luego hace SSH | $0 | Media: la llave de la VPN vive en GitHub; si se filtra, da acceso a la red de administración | Abrir un *peer* nuevo | No recomendada |
| **F. Pull desde el servidor** | `systemd timer` que hace `git fetch` de un *tag* firmado y ejecuta el script | $0 | Buena si se verifica la firma del tag | Más lento; requiere firmar tags | Alternativa a D |

## 4. Requisitos para activar la opción B

1. Autorización escrita del equipo (Issue o comentario en el PR).
2. Settings → Environments → `produccion`: revisores obligatorios, solo la rama `main`.
3. Secretos **del entorno** (no del repositorio): `VERCEL_TOKEN` (con vencimiento), `VERCEL_ORG_ID`,
   `VERCEL_PROJECT_ID`.
4. Copiar la plantilla a `.github/workflows/` en un PR revisado.
5. Primera ejecución acompañada y comparada con `verificar_cabeceras.sh`.

Ninguno de estos pasos se ha hecho.
