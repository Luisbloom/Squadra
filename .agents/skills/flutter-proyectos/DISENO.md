# Diseño: referencias e inspiración

Antes de diseñar una pantalla, busca cómo lo resuelven apps reales y adapta la idea al tema del proyecto. Se toman ideas, no apps enteras.

## Dónde mirar

| Para qué | Dónde |
| --- | --- |
| Apps y pantallas Flutter de código abierto | flutterawesome.com (por ejemplo `/tag/apps-tag/`, `/tag/ui/`), GitHub buscando «flutter <tipo de pantalla>» |
| Paquetes recomendados por categoría | fluttergems.dev, y después su ficha en pub.dev |
| Patrones de apps reales (onboarding, listas, formularios, ajustes) | Mobbin, Dribbble |
| Componentes y reglas de Material 3 | m3.material.io, catálogo de widgets de flutter.dev |

## Herramientas MCP

- **Dart y Flutter (oficial, instalado):** `dart mcp-server`. Analiza y corrige el código, busca paquetes en pub.dev, lanza la app, hace hot reload, lee los errores en ejecución e inspecciona el árbol de widgets. Úsalo para comprobar cada pantalla en la app real.
- **Mobbin (oficial, de pago):** busca pantallas y flujos de apps reales. Solo funciona con un plan Pro o superior; si no está conectado, busca las referencias en la web.
- flutterawesome.com y fluttergems.dev no tienen MCP: se consultan en la web.

## Reglas

- **Idea antes que código.** Toma la estructura, la jerarquía y las interacciones, y escríbelo con los widgets y el tema del proyecto.
- **Si copias código, mira la licencia.** MIT, BSD o Apache: se puede, con un comentario que diga de dónde viene. Sin licencia o GPL: solo como inspiración.
- **Nada de paquetes abandonados.** Antes de añadir uno, en pub.dev: compatible con la versión de Dart actual, actualizado en el último año y con buena puntuación. Si son pocas líneas, escríbelas en lugar de añadir el paquete.
- **Un único estilo.** Colores, tipografía y espaciados salen del `ThemeData` del proyecto, aunque cada referencia venga de un sitio distinto.
- Los requisitos del proyecto y la accesibilidad (contraste, tamaños táctiles, etiquetas) mandan sobre cualquier referencia.
