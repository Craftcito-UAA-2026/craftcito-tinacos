# Craftcito · Distrito Hidráulico

## Dirección visual

- **Concepto:** editorial industrial para una tienda hidráulica, con composición asimétrica, referencias visuales de tubería y fotografías del oficio.
- **Paleta:** verde petróleo principal, terracota como acento de acción, lima mineral como énfasis; fondos hueso y pergamino, texto tinta.
- **Tipografía:** Barlow Condensed para titulares; Manrope para párrafos, etiquetas y controles. Se cargan desde Google Fonts mediante \`google_fonts\` en Flutter.

## Variables de color

| Token Dart | HEX | Uso |
| --- | --- | --- |
| \`CraftPalette.petroleum\` | \`#173B32\` | Identidad, navegación, botones |
| \`CraftPalette.copper\` | \`#D75A38\` | Acentos visuales de gran formato |
| \`CraftPalette.copperDark\` | \`#AD3D25\` | Etiquetas pequeñas sobre fondo claro |
| \`CraftPalette.lime\` | \`#D3E78A\` | Indicadores y llamadas a la acción en fondos oscuros |
| \`CraftPalette.bone\` | \`#F5F0E6\` | Fondo general |
| \`CraftPalette.parchment\` | \`#E9E2D4\` | Secciones y tarjetas destacadas |
| \`CraftPalette.sage\` | \`#C8D1BD\` | Elementos auxiliares |
| \`CraftPalette.cream\` | \`#FFFBF2\` | Superficies |
| \`CraftPalette.ink\` | \`#202C27\` | Texto principal |
| \`CraftPalette.quiet\` | \`#535E55\` | Texto secundario |

Contraste calculado: hueso sobre petróleo, 10.82:1; tinta sobre hueso, 12.74:1; lima sobre petróleo, 9.11:1; terracota oscura sobre hueso, 5.33:1. La terracota brillante no se utiliza como texto pequeño sobre hueso.

## Archivos completos en este cambio

El código está en el repositorio, en la rama \`feature/base-integrador-4-materias\`. **Estos son archivos completos, no fragmentos ni pseudocódigo**:

- \`mobile/craftcito_app/pubspec.yaml\` — dependencias.
- \`mobile/craftcito_app/lib/design/design_system.dart\` — paleta, tipografía y estilos.
- \`mobile/craftcito_app/lib/design/reduced_motion.dart\` — política de movimiento.
- \`mobile/craftcito_app/lib/design/motion_stub.dart\`, \`motion_web.dart\` — detección de \`prefers-reduced-motion\`.
- \`mobile/craftcito_app/lib/design/reveal_on_scroll.dart\` — aparición al desplazarse.
- \`mobile/craftcito_app/lib/main.dart\` — navegación y tema general.
- \`mobile/craftcito_app/lib/screens/editorial_hero.dart\` — composición asimétrica de portada.
- \`mobile/craftcito_app/lib/screens/catalog_filters.dart\` — búsqueda, zona y categorías.
- \`mobile/craftcito_app/lib/screens/catalog_screen.dart\` — productos, bento, masonry y carrito.
- \`mobile/craftcito_app/lib/screens/product_artwork.dart\` — arte referencial por familia.
- \`mobile/craftcito_app/lib/screens/shopping_sheets.dart\` — ficha y resumen de compra.
- \`mobile/craftcito_app/lib/screens/login_dialog.dart\` — ingreso por rol.
- \`mobile/craftcito_app/lib/screens/staff_access_screen.dart\`, \`role_panel.dart\` — reparto y administración.
- \`mobile/craftcito_app/lib/screens/orders_screen.dart\`, \`tracking_screen.dart\` — historial y mapa.
- \`mobile/craftcito_app/test/catalog_layout_test.dart\`, \`responsive_motion_test.dart\` — pruebas de catálogo, móvil y movimiento reducido.

El código de FastAPI, PostgreSQL, las compras simuladas y los permisos de los tres roles permanece en el mismo proyecto y se utiliza mediante \`AppState\` / \`ApiClient\`.

## Funcionalidad y límites

- El catálogo recibe datos de la API: búsqueda por texto, filtrado por categorías, zona y páginas.
- El carrito conserva los productos seleccionados al paginar y utiliza el endpoint existente para registrar pedidos simulados.
- Clientes, repartidores y administradores siguen usando flujos de acceso distintos con permisos verificados por FastAPI.
- El contenido del catálogo es sintético. El banner incluye una fotografía editorial de Unsplash de instalaciones industriales; los dibujos de cada producto representan su categoría, **no el SKU específico**. Fuente de foto: https://unsplash.com/photos/silver-pvc-pipe-with-water-tank-m9GRnDSlcf0
- La fotografía remota tiene un dibujo referencial de reemplazo si no se puede descargar.
- La ruta de reparto, el pago y la posición del vehículo siguen siendo simulaciones de la entrega académica.

## Movimiento y accesibilidad

- Las entradas se animan con opacidad y una traslación pequeña.
- Los productos dentro de los slivers se construyen al llegar a su posición y aparecen suavemente.
- Botones y tarjetas tienen respuesta visual al ratón y al clic mediante InkWell y AnimatedContainer.
- \`reducedMotionOf\` consulta tanto las señales de accesibilidad de Flutter como \`matchMedia('(prefers-reduced-motion: reduce)')\` en Web. Si se solicita movimiento reducido, las entradas, los hovers desplazados y los scrolls animados se desactivan.
- Todos los botones siguen siendo operativos mediante teclado y lectores de accesibilidad de Flutter.

## Pruebas reproducibles en Windows

En PowerShell, dentro de la carpeta raíz del repositorio, después de guardar cualquier cambio local:

\`\`\`powershell
git -c gc.auto=0 -c maintenance.auto=false fetch origin feature/base-integrador-4-materias
git -c gc.auto=0 -c maintenance.auto=false merge --ff-only origin/feature/base-integrador-4-materias
cd mobile\craftcito_app
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --web-port=8085 --dart-define=API_BASE_URL=http://localhost:8000
\`\`\`

Docker y las bases de datos existentes deben estar iniciados. No usar \`docker compose down -v\`.
