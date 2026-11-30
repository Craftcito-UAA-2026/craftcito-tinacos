# Ciberseguridad — Base técnica y plan de evidencias

**Responsables y supervisores de todos los componentes:** Luis Noé Carreto Gómez y Salvador Amézquita Aguiñaga. Uriel no está asignado a Seguridad. El resto del equipo debe aportar componentes técnicos verificables.

## Topología actual y límite de confianza

```text
Android / Web / Windows (cliente Flutter)
              | HTTP loopback en desarrollo; HTTPS requerido antes de exponer
     FastAPI:8000 (Docker; acceso externo bloqueado por bind 127.0.0.1)
           |       |        |
         Norte   Centro     Sur (tres nodos PostgreSQL en red privada Docker)
           +---------------> MongoDB (analítica por worker/outbox)
```

Los tres nodos son **fragmentos de datos independientes**, no hay replicación ni failover implementado. Para cumplir la arquitectura distribuida local-remota deben definirse después las máquinas anfitrionas, la conectividad VPN, el orquestador/consenso y los secundarias por fragmento. No basta con tres contenedores en el mismo host para demostrar nodos remotos.

## Riesgos CIA iniciales

| Activo / punto vulnerable | Amenaza | C/I/D | Control base y evidencia a producir |
|---|---|---|---|
| Usuarios / autenticación API | robo de sesión y fuerza bruta | C/I | Argon2, JWT firmado, CORS limitado; probar 401/403; pendiente rate limiting y rotación |
| Inventario / pedidos en PostgreSQL | doble venta del último tinaco | I | transacción + trigger y CHECK>=0; probar compras paralelas reales |
| Nodos locales/remotos | caída, pérdida, split-brain | D/I | volúmenes, backup y futura replicación/quórum; registrar simulación de caída |
| Red API-base datos | escucha de tráfico | C | red Docker privada local; desplegar TLS, WireGuard y firewall para conexión remota |
| SSH de administración | contraseña o claves filtradas | C/I | usar llaves, prohibir contraseñas y root remoto (pendiente) |
| Archivos de evidencias | acceso indebido a imágenes | C | archivos privados con UUID, autorización; cifrado en reposo pendiente |
| MongoDB y eventos | analítica desincronizada o exfiltración | I/C | outbox idempotente; autenticación; red privada; revisar índices |
| Dependencias de IA | paquetes falsos, código vulnerable | C/I/D | pip-audit, Bandit, Ruff, revisión PR, bitácora; no subir credenciales a IA |
| Datos personales | exposición por logs o datasets reales | C | solo datos sintéticos y minimización; seudonimización pendiente |

## Riesgo aceptado temporalmente en el MVP

El cliente Flutter guarda un token JWT en `SharedPreferences` para facilitar las pruebas. **Esto no es una custodia segura de tokens de sesión en dispositivos reales.** Antes de entregar una app usada con información real, sustituir por almacenamiento seguro compatible con Android/escritorio, revisar la estrategia web (cookies HttpOnly/SameSite o equivalente), expiración y revocación. No usar datos reales mientras esta limitación siga vigente.

## Etapas concretas

| Hito | Protección prevista | Herramienta | Demostración requerida | Estado |
|---|---|---|---|---|
| Base 25–27 nov | API auth, roles, variables de entorno y red privada | FastAPI, Argon2, JWT, Docker, PostgreSQL | acceso 401/403, puertos locales, transacción | Código base, falta prueba en Docker |
| Fase 2 | Firewall / NAT / ACL / VPN y SSH con llaves en nodos locales y remotos | Ubuntu Server, UFW/nftables, WireGuard, OpenSSH | tabla de puertos; capturas SSH y VPN; bloqueo demostrado | Pendiente |
| Fase 3 | HTTPS/TLS, cifrado simétrico y firma asimétrica de archivo | Caddy/NGINX, cryptography/OpenSSL | TLS verificado, prueba de cifrado y verificación de firma | Pendiente |
| Fase 4 | Hardening, IDS y captura de tráfico | AIDE, Suricata, tcpdump/Wireshark | alertas, baseline AIDE, captura de conexión cifrada | Pendiente |
| Fase 5 | Verificación y cierre | nmap, OWASP ZAP, Bandit, pip-audit, pytest | informe de hallazgos corregidos, solo red propia | Pendiente |

**Marco legal para revisión humana:** Ley Federal de Protección de Datos Personales en Posesión de los Particulares (México, legislación vigente), aviso de privacidad, finalidades, consentimiento y medidas de seguridad. No asumir que un dataset ficticio legitima usar datos reales. Validar las obligaciones aplicables con fuentes oficiales antes del informe final.

## Instrucciones de operación

- Nunca exponer contraseñas, secretos JWT ni respaldos en GitHub; usar `.env` ignorado.
- Desarrollo local: `127.0.0.1:8000`, `127.0.0.1:5433–5435`, `127.0.0.1:27018`.
- Para dispositivo Android físico, **no** cambiar el bind a `0.0.0.0` en una Wi-Fi pública; usar túnel/VPN o red controlada y TLS.
- Monitoreo inicial: `docker compose ps`, `/health` y endpoint Admin `/v1/admin/metrics` (conexiones y bytes).
- Respaldo: scripts en `scripts/backup.sh` y restauración bajo supervisión.

## Demostración criptográfica opcional (no integrada al flujo de negocio)

En `backend/scripts/crypto_demo.py` se provee un ejemplo aislado con **AES-256-GCM** y **Ed25519** que genera claves efímeras, cifra/descifra un mensaje ficticio y verifica una firma. Ejecutar con `python -m scripts.crypto_demo` desde `backend`. Esto NO demuestra cifrado en reposo de todas las BD ni firma de documentos finales; se requiere integrar y custodiar llaves con controles reales.
