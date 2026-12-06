# Evidencias de la app de Windows (las toma el equipo)

Ejecutable: `mobile/craftcito_app/build/windows/x64/runner/Release/craftcito_app.exe`, compilado el 2026-12-06
desde la rama `audit/cierre-final` (incluye el botón de tema de la portada) con
`flutter build windows --release --dart-define=API_BASE_URL=https://craftcito.duckdns.org/api`.

El control automático de la ventana desde la sesión de IA bloqueó el equipo y se abandonó, así que estas
capturas las toma una persona. Recorte solo la ventana de Craftcito (Win + Shift + S) y guarde cada imagen en
esta carpeta con el nombre indicado. **No capture contraseñas ni la pantalla de inicio de sesión con datos escritos.**

| Archivo | Qué mostrar |
|---|---|
| `01_portada_tema.png` | Portada con el botón de tema (arriba a la derecha) en claro y luego en oscuro |
| `02_catalogo_1000.png` | Tienda con «1000 productos» |
| `03_promocion_bombas.png` | Filtro «Con descuento»: bombas con −10 % y precio tachado |
| `04_atajos.png` | `Ctrl+K` (o `/`) coloca el cursor en la búsqueda; `Esc` la limpia |
| `05_ventana_angosta.png` | Ventana reducida a ~400 px de ancho: navegación inferior, sin desbordes |
| `06_ventana_ancha.png` | Ventana maximizada: pestañas superiores |
| `07_administracion.png` | Panel de administración (promociones o métricas) tras iniciar sesión como administrador |
| `08_seguimiento.png` | Seguimiento de un pedido con el mapa, si hay un pedido de prueba |

Al terminar, avise a Claude para revisar las imágenes y registrarlas en `ESTADO_ENTREGA_FINAL.md`.
