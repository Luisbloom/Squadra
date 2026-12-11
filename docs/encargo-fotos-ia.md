# Encargo: fotos propias generadas con IA para la landing de Squadra

> **Hecho** (commit `9eae66d`). Las siete fotos de `web/landing/img/` ya son propias; desde el 11/12 se sirven también en anchuras de 500/600, 960 y 1440 px. Se conserva como registro del encargo.

Para Codex. Sustituye las 7 fotos de Wikimedia Commons de la landing (`web/landing/img/`) por fotos **nuevas, generadas con IA**, que cumplan la misma función y mantengan la estética de la página.

## Contexto

- Squadra es una app para equipos **amateur de fútbol sala** (España): convocatorias, alineaciones, cuotas y gastos.
- La landing es `web/index.html`, con estilos en `web/landing/landing.css`. Para verla, sirve `build/web` o el proyecto y abre `/?landing`.
- Estética de la página:
  - fondo casi negro `#14171C`, dorado `#E8C25A`, texto `#ECEEF2`;
  - titulares en Anton y texto en Barlow;
  - las fotos van siempre bajo un velo oscuro (degradados en el CSS), así que deben aguantar oscurecerse sin quedar planas.
- Las fotos actuales son **solo referencia**: analiza su composición, encuadre, luz y ambiente, y crea imágenes propias. **No** las edites, no las uses como imagen base y no copies caras, dorsales, patrocinadores ni escudos concretos.

## Estilo común a todas

- Fotografía realista de reportaje deportivo amateur, no de estudio ni de publicidad: pabellón municipal español, parqué o pista sintética azul/verde con líneas de fútbol sala, porterías de 3 × 2 m, gradas pequeñas, focos de techo.
- Luz de pabellón: fría arriba, con reflejos en la pista. Contraste medio. Grano ligero, como una cámara réflex a ISO alto.
- Paleta que case con la web: azules y grises de la pista. Las equipaciones pueden llevar **acentos amarillo/dorado** (cerca de `#E8C25A`) frente a un rival en azul oscuro o blanco. Nada de colores chillones.
- Gente diversa y creíble (edad 18–40, hombres y mujeres, cuerpos normales), con gestos naturales. Que no parezcan modelos.
- **Prohibido:**
  - texto legible, logotipos, marcas, patrocinadores reales y escudos de clubes existentes;
  - caras de personas reales o famosas;
  - manos o pies deformes, balones duplicados, porterías imposibles;
  - el balón de fútbol 11: el de sala es más pequeño y bota poco.
- Los dorsales, si se ven, son números sueltos sin nombre.

## Las 7 imágenes

Mantén **el mismo nombre de archivo, formato WebP y proporción**. Genera a mayor resolución si puedes y exporta a la medida indicada, con calidad ~80. Procura no superar el peso orientativo.

| Archivo | Medida | Peso máx. | Dónde va y qué debe tener | Referencia que sustituye |
|---|---|---|---|---|
| `portada.webp` | 1920 × 1440 | 320 KB | **Portada** a pantalla completa, con «SQUADRA» gigante encima en el tercio superior y botones en el inferior. Plano general desde la grada alta: pista entera con un partido en juego, grada con público. El tercio superior debe ser tranquilo (techo, focos o grada lejana) para que se lea el texto blanco. El CSS centra en `center 60%`. | Pabellón lleno de Xerez |
| `pina.webp` | 1920 × 1440 | 250 KB | **Franja «TEMPORADA 2026·27»**, con el texto a la izquierda bajo un velo oscuro que va de izquierda a derecha. Un equipo haciendo piña en la pista antes de empezar, visto de lado. El grupo debe quedar en la **mitad derecha**, con la izquierda más vacía (pista o banquillo). El CSS centra en `center 35%`. | Equipo de Xerez haciendo piña |
| `penalti.webp` | 1200 × 800 | 120 KB | **Galería, foto grande.** Lanzamiento de penalti o doble penalti: el portero agachado bajo los palos y el lanzador a punto de chutar. Acción congelada. | Penalti de Frettie |
| `regate.webp` | 1000 × 1250 (vertical) | 120 KB | **Galería, foto vertical.** Una **jugadora** conduciendo el balón pegado al pie, plano medio-corto y con el fondo desenfocado. | Regate en pista cubierta |
| `carrera.webp` | 1200 × 800 | 90 KB | **Galería.** Dos jugadores disputando el balón junto a la banda, a la carrera. | Carrera de Frettie |
| `equipo.webp` | 1200 × 800 | 130 KB | **Galería.** Foto de equipo amateur posando tras el partido: una fila de pie y otra agachada, mixto o masculino, con la equipación con acentos dorados. Sonrisas naturales, sudor y algún peto. | Equipo de Juliandes |
| `celebracion.webp` | 1200 × 900 | 90 KB | **Galería, celda baja y ancha** (se recorta mucho en vertical). Un equipo celebra un gol abrazado en el centro de la pista. Que la acción esté en la **franja central horizontal**. | Celebración de Xerez |

En la galería, todas las fotos se ven con `object-fit: cover` en celdas de unos 210 px de alto. Que el sujeto principal no quede pegado al borde.

## Después de generarlas

1. Reemplaza los 7 archivos en `web/landing/img/` con los mismos nombres.
2. Repasa los `alt` de esas imágenes en `web/index.html` para que describan lo que sale en las fotos nuevas. Busca `landing/img/`. `regate.webp` hoy dice «Una jugadora conduce el balón…».
3. **Quita los créditos de Wikimedia** del pie: el párrafo `<p class="l-caja l-creditos">…</p>` de `web/index.html`. Ya no habrá fotos de terceros. Deja la línea «Desarrollada por Luis Miguel Pablos Orge».
4. Si el párrafo de créditos tenía estilos propios (`.l-creditos` en `landing.css`), bórralos si ya no se usan.
5. Comprueba que el texto se lee sobre la portada y la franja en `/?landing` a 1440, 768 y 390 px, y que en la galería no se cortan cabezas ni el balón.
6. Trabaja en una rama desde `preproduccion` y abre un PR contra `preproduccion`. No publiques: Luis Miguel revisa antes.

## Opcional

`recursos/imagenes/acceso.jpg` es la foto del acceso de la app: un jugador de espaldas con el 10, en un pabellón oscuro. Si quieres que todo case, genera una versión con la misma composición (1400 × 933, jugador en el **tercio derecho**) y la equipación con acentos dorados. Solo si queda claramente mejor que la actual.
