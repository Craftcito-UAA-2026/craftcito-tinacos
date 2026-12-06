# Reporte técnico — Craftcito (Proyecto Integrador, Ago–Dic 2026)

> Esqueleto con referencias a lo construido. Las secciones marcadas **[EQUIPO]**
> (introducciones, conclusiones, marco legal, decisiones de diseño) deben redactarlas
> los integrantes: los lineamientos §5.2 prohíben delegarlas a la IA sin revisión.

## Presentación
Equipo 05 · UAA · Ingeniería en Sistemas Computacionales. Integrantes y componente que defiende cada uno: **[EQUIPO]**.

## 1. Ingeniería de Datos I
- Introducción **[EQUIPO]**
- Contenido:
  - Análisis de requerimientos y patrones de acceso: `docs/data/DECISIONES.md`
  - Esquema normalizado, índices, función, procedimiento y trigger: `database/001_schema.sql`
  - Fragmentación horizontal por zona y directorio: `backend/app/config.py`; carga de 100 000 pedidos: `backend/scripts/cargar_pedidos_sinteticos.py`
  - Replicación, elección de primario, partición de red: `docs/data/REPLICACION_Y_FAILOVER.md`, `docs/evidencias/replicacion/`
  - Monitoreo y respaldo/recuperación: árbitro (`monitoreo.jsonl`), `/v1/admin/metrics`, `docs/evidencias/datos/respaldo_y_recuperacion.md`
  - Usuarios, roles, privilegios, seudonimización: `database/002_seguridad.sql`, `docs/evidencias/seguridad/privilegios_bd.md`
  - MongoDB analítico: outbox + `craftcito_analitica.reportes_ventas`
  - Postura CAP (propuesta CP con quórum síncrono) **[EQUIPO: validar y justificar]**
- Cifrado en reposo: disco administrado de Azure. TLS interno de PostgreSQL con `verify-full` activo en
  producción desde el 2026-12-06 (fases 1 y 2; `docs/infra/TLS_POSTGRES.md`, `docs/evidencias/cierre/2026-12-06/correcciones_pr44/seguridad/tls_postgres.txt`)
- Conclusiones **[EQUIPO]** · Bibliografía **[EQUIPO]**

## 2. Programación Python
- Contenido: paquetes `app/` y `scripts/`, entorno virtual, Ruff (PEP 8), excepciones propias
  (`StockInsuficienteError`, `CifradoError`, `ArbitroError`, `FirmaInvalidaError`, `CargaError`),
  `try/except/else/finally` (`arbitro_failover.sondear`, `analyze_system.guardar_en_mongo`),
  JSON/CSV con `with`, pandas, POO/SOLID, DB-API 2.0 con transacciones, pymongo,
  cuatro gráficas (incluido el tiempo medio de entrega simulado) y proceso de análisis (`docs/evidencias/analisis/`), 59 pruebas con 93 % de cobertura.
- Conclusiones **[EQUIPO]** · Bibliografía **[EQUIPO]**

## 3. Programación de Dispositivos Móviles
- Contenido: `docs/mobile/RUBRICA_Y_AVANCE.md`
- Evidencias de ejecución real en Android, Windows y web **[EQUIPO: capturas]**
- Conclusiones **[EQUIPO]** · Bibliografía **[EQUIPO]**

## 4. Seguridad en Sistemas de Cómputo I
- Análisis de riesgos CIA (incluida IA): `docs/security/PLAN.md`
- Controles y evidencias: `docs/security/CONTROLES_Y_EVIDENCIAS.md`
- Marco legal (LFPDPPP, aviso de privacidad) **[EQUIPO]**
- Conclusiones **[EQUIPO]** · Bibliografía **[EQUIPO]**

## 5. Uso de IA
Resumen de `docs/BITACORA_IA.md`: en qué se usó, qué funcionó, qué falló y cómo se verificó.
Ejemplos de fallas detectadas y corregidas durante la verificación: `ALTER SYSTEM` no acepta
parámetros enlazados; Git Bash convirtió `/api` en una ruta de Windows y rompió la build web;
`permission_handler` 13 exigía un SDK de Android no instalado. **[EQUIPO: completar y firmar]**
