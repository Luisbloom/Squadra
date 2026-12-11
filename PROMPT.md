# Prompt de arranque

Este es el mensaje con el que empezó el proyecto, el 19 de noviembre de 2026, en una carpeta vacía con las skills y el MCP de Dart ya preparados. Lo que la app tiene que hacer está en [docs/requisitos.md](docs/requisitos.md); el estado del trabajo, en [docs/plan.md](docs/plan.md).

---

Proyecto Flutter nuevo. Usa la skill flutter-proyectos.

Lo primero: guarda los requisitos en docs/requisitos.md. Son la referencia del proyecto y mandan sobre cualquier otra cosa.

La app se llama Squadra y sirve para organizar la temporada de un equipo de fútbol sala:
- Temporada con nombre del equipo, sede y fechas. Agenda de entrenamientos, partidos, reuniones y desplazamientos, con pabellón, hora de convocatoria y notas de equipamiento. Gastos de alquiler de pistas, inscripciones, balones y transporte. Documentos: reservas de pista, reglamentos, recibos y fotos de equipamiento.
- Cargos: responsable, entrenador o capitán, y jugador. El jugador solo consulta, pero puede aparecer en el reparto de un gasto. Si ves mejor otro reparto de permisos, propónmelo antes de hacer el SQL.
- La comprobación principal: la capitana cambia un entrenamiento de pabellón y un jugador con la agenda abierta ve la nueva ubicación; después se registra un gasto de 10 € entre tres jugadores, que se reparte en 3,34 €, 3,33 € y 3,33 € y se conserva al reabrirlo.
- Las funciones extra se eligen al final, no ahora.

Datos del proyecto:
- Nombre del proyecto: squadra. Nombre visible en la app: Squadra. Crea el proyecto Flutter en esta misma carpeta con `flutter create --project-name squadra .` (la carpeta se llama «Squadra», con mayúscula, y Flutter exige minúsculas). No borres PROMPT.md, .mcp.json, .claude/ ni .agents/.
- Las skills del proyecto están en .claude/skills (Claude Code) y .agents/skills (Codex). El MCP de Dart y Flutter está en .mcp.json.
- Nombres de tablas, columnas, clases y archivos en español.
- Supabase: proyecto nuevo, que ya he creado. Ayúdame a conectar el MCP de Supabase a este proyecto si hace falta y pídeme la URL y la clave publicable cuando las necesites.
- En Supabase he desactivado «Grant API access to new tables automatically» y activado «Enable RLS on new tables automatically». Cada migración debe incluir los GRANT explícitos para el rol authenticated, y nada para anon salvo lo imprescindible.
- Plataforma: Android y web. La web me sirve como segunda sesión para probar.
- Inicio de sesión: correo y contraseña, con recuperación por correo.
- Diseño: antes de cada pantalla busca referencias en flutterawesome.com, fluttergems.dev y apps reales, como dice DISENO.md de la skill, y adáptalas a un estilo propio y coherente para Squadra.
- Usa el MCP de Dart y Flutter para analizar el código, lanzar la app y comprobar cada pantalla funcionando.

Sigue el flujo de la skill:
1. Resúmeme lo que hay que cumplir y las dudas que veas en los requisitos.
2. Escribe el SQL como migraciones en supabase/migrations/: tablas, restricciones, RLS, funciones atómicas, Storage privado y Realtime. Dime cómo ejecutarlas y yo lo hago.
3. Comprueba que la base de datos ha quedado bien y hazme el plan por módulos sin programar nada. Cada comprobación de los requisitos tiene que estar cubierta por algún módulo, incluidos el README, los datos de demostración y las pruebas.
4. Cuando apruebe el plan, ejecútalo tú solo y para únicamente en los puntos de parada.
