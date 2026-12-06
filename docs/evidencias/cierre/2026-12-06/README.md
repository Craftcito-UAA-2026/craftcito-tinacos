# Auditoría de cierre — 2026-12-06

Versión auditada: `main` `3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3`. La auditoría revisó producción **en modo lectura**;
después, con autorización de Luis, se desplegó la versión final (sección «Despliegue»). Ningún archivo contiene contraseñas, tokens ni valores del `.env`
(solo nombres de variables); las direcciones son internas de la VPN o de Docker.

| Archivo | Qué comprueba | Cómo se obtuvo |
|---|---|---|
| `ci_version_final.txt` | Python, Flutter (con APK) e Infra CI de `3791bd4` | API pública de GitHub (`/commits/<sha>/check-runs`) |
| `produccion_publica.txt` | Estado de la API y de la web publicadas | `curl` desde internet, sin credenciales |
| `azure_lectura.txt` | Versión desplegada, contenedores, UFW, WireGuard, SSH, certificado, Fail2ban, AIDE, auditd, datos por nodo, roles y cuenta de cada contenedor | SSH por WireGuard con la llave del equipo; comandos de lectura (`git`, `systemctl`, `ss`, `ufw status`, `wg show`, `sshd -T`, `psql` con `SELECT`) |
| `flujo_compra_local.txt` | Flujo completo de la versión final: búsqueda, filtros, promoción, vista previa, 426, 422, idempotencia concurrente, 409, detalle histórico, RBAC | Script contra la pila local con `compose.yaml` de `3791bd4` |
| `pruebas_locales.txt` | pytest con cobertura, ruff, bandit, pip-audit, `flutter analyze` y `flutter test` | Ejecución local sobre la rama de auditoría |

## Despliegue del 2026-12-06 (carpeta `despliegue/`)

Autorizado por Luis Noé Carreto Gómez en la sesión. Ejecutado por SSH (WireGuard) siguiendo
`docs/infra/DESPLIEGUE_VERSION_FINAL.md`, de `4aee330` a `3791bd4`.

| Archivo | Comando | Resultado |
|---|---|---|
| `ps_antes.txt`, `conteos_antes.txt`, `mongo_antes.txt`, `servicios_antes.txt`, `cambios_servidor.diff` | Fotografía §1.3 y ediciones manuales §1.2 | 7 servicios; 48 productos por zona; las dos ediciones (7 `restart`, redirección sin `:8443`) ya están en `3791bd4` |
| `respaldo.log` | `respaldo_produccion.sh` con `CRAFTCITO_DOCKER="sudo docker"` | `Respaldo listo y validado en /home/craftcito/respaldos/2026-12-06_074502` |
| `aplicar.log` | `actualizar_produccion.sh --aplicar 3791bd4…` | `DESPLIEGUE CORRECTO`; health `ready`, una HSTS, worker con su cuenta |
| `catalogo_*.txt` | `catalogo_demo` simulacro, `--apply`, `--verify`, repetición | +952 por zona; 1000/1000; pedidos y usuarios conservados; repetición +0 |
| `verificacion.txt` | Comprobaciones §5 | `PROMOCIONES ALINEADAS`; sin contenedor `migraciones`; volúmenes, UFW y `sshd_config` sin cambios |
| `vercel.txt` | `preparar_vercel.sh` + `vercel deploy --prod` | Web nueva; rollback: `craftcito-j26it5m4n` |

El `.env` solo recibió 4 líneas nuevas (cuentas del worker); se comprobó con SHA-256 que las existentes no
cambiaron. Ningún archivo de esta carpeta contiene contraseñas (los hexadecimales largos de `aplicar.log` son
digests de imágenes Docker).

Las correcciones posteriores a la revisión del PR #44 (cuentas efectivas, TLS interno, Postfix, nmap, ZAP y
web) están en [`correcciones_pr44/`](correcciones_pr44/README.md).

## Hallazgos

| # | Hallazgo | Dónde | Estado |
|---|---|---|---|
| H1 | Azure y Vercel seguían en `4aee330` (versión anterior) | `azure_lectura.txt`, `produccion_publica.txt` | **Corregido**: desplegado `3791bd4` (ver `despliegue/`) |
| H2 | En producción el worker se conectaba como `craftcito` (superusuario) | `azure_lectura.txt` | **Corregido**: `craftcito_worker` |
| H3 | PostgreSQL de producción con `ssl=off` | `azure_lectura.txt` | **Corregido**: TLS interno fases 1 y 2 (`correcciones_pr44/seguridad/tls_postgres.txt`) |
| H4 | Dos cabeceras HSTS en la API publicada | `produccion_publica.txt` | **Corregido**: una sola HSTS |
| H5 | Postfix escucha en `0.0.0.0:25`; UFW lo bloquea desde internet | `azure_lectura.txt` | **Corregido**: solo loopback (`correcciones_pr44/seguridad/postfix_loopback.txt`) |
| H6 | La portada no tenía botón de tema para visitantes | Revisión de la web local | Corregido en esta rama, con prueba |
| H7 | El `.env` de producción no tiene las cuentas del worker | `azure_lectura.txt` (solo nombres) | **Corregido**: 4 variables agregadas; líneas existentes sin cambios (SHA-256) |

## Lo que no se pudo comprobar aquí

- Pruebas en Android físico del APK final (requieren el teléfono y la llave de firma de Salvador).
- Capturas de los flujos en la app de Windows: el ejecutable se compiló contra la API de producción, pero esta
  sesión no puede controlar su ventana (el intento del 2026-12-06 bloqueó el equipo). Las toma el equipo con la
  guía `correcciones_pr44/windows/LEEME.md`.
- NSG y cifrado del disco en el portal de Azure (sin acceso al portal).
