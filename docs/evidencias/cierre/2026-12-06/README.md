# Auditoría de cierre — 2026-12-06

Versión auditada: `main` `3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3`. Producción se revisó **solo en modo lectura**:
no se reinició, desplegó ni modificó nada. Ningún archivo contiene contraseñas, tokens ni valores del `.env`
(solo nombres de variables); las direcciones son internas de la VPN o de Docker.

| Archivo | Qué comprueba | Cómo se obtuvo |
|---|---|---|
| `ci_version_final.txt` | Python, Flutter (con APK) e Infra CI de `3791bd4` | API pública de GitHub (`/commits/<sha>/check-runs`) |
| `produccion_publica.txt` | Estado de la API y de la web publicadas | `curl` desde internet, sin credenciales |
| `azure_lectura.txt` | Versión desplegada, contenedores, UFW, WireGuard, SSH, certificado, Fail2ban, AIDE, auditd, datos por nodo, roles y cuenta de cada contenedor | SSH por WireGuard con la llave del equipo; comandos de lectura (`git`, `systemctl`, `ss`, `ufw status`, `wg show`, `sshd -T`, `psql` con `SELECT`) |
| `flujo_compra_local.txt` | Flujo completo de la versión final: búsqueda, filtros, promoción, vista previa, 426, 422, idempotencia concurrente, 409, detalle histórico, RBAC | Script contra la pila local con `compose.yaml` de `3791bd4` |
| `pruebas_locales.txt` | pytest con cobertura, ruff, bandit, pip-audit, `flutter analyze` y `flutter test` | Ejecución local sobre la rama de auditoría |

## Hallazgos

| # | Hallazgo | Dónde | Estado |
|---|---|---|---|
| H1 | Azure y Vercel siguen en `4aee330` (versión anterior) | `azure_lectura.txt`, `produccion_publica.txt` | Procedimiento listo: `docs/infra/DESPLIEGUE_VERSION_FINAL.md`. Requiere autorización |
| H2 | En producción el worker se conecta como `craftcito` (superusuario) | `azure_lectura.txt` | Se corrige al desplegar |
| H3 | PostgreSQL de producción con `ssl=off` | `azure_lectura.txt` | `TLS_POSTGRES.md` después del despliegue |
| H4 | Dos cabeceras HSTS en la API publicada | `produccion_publica.txt` | Se corrige al desplegar (gateway de `main`) |
| H5 | Postfix escucha en `0.0.0.0:25`; UFW lo bloquea desde internet | `azure_lectura.txt` | Propuesta en `DESPLIEGUE_VERSION_FINAL.md` §7. Requiere autorización |
| H6 | La portada no tenía botón de tema para visitantes | Revisión de la web local | Corregido en esta rama, con prueba |
| H7 | El `.env` de producción no tiene las cuentas del worker | `azure_lectura.txt` (solo nombres) | Paso 2.1 del despliegue |

## Lo que no se pudo comprobar aquí

- Pruebas en Android físico del APK final (requieren el teléfono y la llave de firma de Salvador).
- Capturas de los flujos en la app de Windows: el ejecutable se compiló, pero esta sesión no puede controlar
  su ventana. Las capturas que se intentaron se borraron porque mostraban texto que el usuario estaba escribiendo.
- NSG y cifrado del disco en el portal de Azure (sin acceso al portal).
