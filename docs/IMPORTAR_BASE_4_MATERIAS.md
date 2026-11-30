# Carga inicial del código de las cuatro materias

**Estado:** pendiente de subir los 59 archivos de código fuente a esta rama. Este documento **no** equivale a la implementación subida.

## Objetivo de la rama
Importar y revisar la base inicial del integrador Craftcito:
- `backend/`: API FastAPI, pruebas, pandas, Matplotlib, datos sintéticos y servicios.
- `database/`: esquema PostgreSQL, funciones, procedimientos y triggers.
- `mobile/craftcito_app/`: base Flutter con catálogo, pedidos y seguimiento ficticio.
- `docs/security/`: matriz CIA y plan de implementación.
- `compose.yaml`, `.env.example`, workflows y scripts de pruebas.

## Flujo de trabajo
1. Extraer el paquete **Craftcito_Para_Subir_GitHub.zip** en Windows.
2. Revisar `SUBIR_CRAFTCITO_A_GITHUB.ps1` y ejecutarlo desde PowerShell con Git instalado.
3. El script coloca los archivos en esta rama, sin modificar `main`.
4. Revisión humana de código, credenciales y resultados; ejecutar `docker compose up --build -d` y los tests.
5. Integrar únicamente mediante Pull Request aprobado por otro integrante.

## Condiciones de seguridad
No subir `.env`, claves, tokens, bases de datos personales, cachés, `.coverage` ni salidas generadas. Mantener solamente `.env.example` con valores **de ejemplo**.

## Estado real de pruebas
En el entorno de preparación se ejecutaron pruebas unitarias Python, pero **Docker y Flutter no se ejecutaron ni validaron aquí**. Las pruebas de integración y seguridad quedan pendientes en el equipo del proyecto.

**Uso de IA:** base generada con asistencia de ChatGPT, requiere revisión y registro en bitácora antes de integrarse.
