# Calendario oficial y plan realista de trabajo

| Entrega | Fecha | Meta y evidencia |
|---|---|---|
| Primera | 11-nov-2026 | propuesta, GitHub, criterios, IA; ya ocurrió |
| Segunda | 18-nov-2026 | estructura Python/DB/Flutter, análisis de seguridad; ya ocurrió |
| Tercera | **27-nov-2026** | MVP ejecutable con Docker, catálogo, registro, pedido, SQLite y pruebas básicas; documentación de límites |
| Final | **04-dic-2026** | replicación/fallas, seguridad avanzada, MongoDB, tres plataformas y defensa |

## Prioridad hasta el 27 de noviembre

1. `docker compose up --build -d`; tres PostgreSQL saludables, API y Mongo.
2. Registrar un usuario; crear pedido del último tinaco; demostrar rollback real bajo concurrencia.
3. Iniciar Flutter web, cargar catálogo y realizar pedido real contra API.
4. Ejecutar tests y guardar capturas/logs.
5. Anotar lo pendiente honestamente, sin declarar replicación ni VPN terminadas.

## Primeros minutos en Windows

```powershell
Copy-Item .env.example .env
notepad .env
# Cambia las tres contraseñas y JWT_SECRET; guarda el archivo.
docker compose up --build -d
docker compose ps
Start-Process http://localhost:8000/docs
```

**En otra terminal:**

```powershell
cd mobile/craftcito_app
flutter create --platforms=android,web,windows .
flutter pub get
flutter run -d chrome --web-port=8085 --dart-define=API_BASE_URL=http://localhost:8000
```

Para Android emulador: `flutter run -d <emulador> --dart-define=API_BASE_URL=http://10.0.2.2:8000`. Para teléfono físico: usar IP de servidor seguro con conectividad/control de puertos; no funcionar con localhost del teléfono.

### Comprobación rápida automatizada

Una vez que el stack esté saludable se puede ejecutar `powershell -ExecutionPolicy Bypass -File scripts/smoke.ps1` desde la raíz. Este script registra un usuario sintético, consulta productos, confirma una venta simulada y lee el seguimiento. **No reemplaza** las pruebas de concurrencia, VPN, replicas o seguridad.
