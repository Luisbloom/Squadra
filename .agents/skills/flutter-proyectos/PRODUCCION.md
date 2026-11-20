# Producción

Reglas para cualquier proyecto que vaya a tener usuarios y datos reales. Los comandos de Supabase cambian entre versiones: compruébalos con `supabase <comando> --help` o en la documentación antes de usarlos.

## Entornos separados

- **Dos proyectos de Supabase:** `<app>-dev` para desarrollar y probar, `<app>-prod` con los datos reales. Nunca se prueba contra producción.
- **El agente solo se conecta a desarrollo.** El servidor MCP de Supabase apunta al `project_ref` de dev. Si alguna vez necesita mirar producción, en modo lectura (`read_only=true`).
- **La app no lleva el entorno escrito en el código.** URL y clave publicable llegan al compilar:

  ```dart
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey = String.fromEnvironment('SUPABASE_KEY');
  ```

  ```
  flutter build web --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...
  ```

- Cada entorno tiene su configuración de Auth: proveedores (Google), Site URL y Redirect URLs.

## Migraciones con historial

Un único `schema.sql` solo sirve para arrancar. En cuanto hay datos reales, cada cambio es una migración nueva:

1. `supabase init` (una vez) crea `supabase/migrations/`.
2. `supabase migration new <que_cambia>` crea el archivo con fecha; dentro, solo el SQL de ese cambio.
3. Se aplica primero en desarrollo y después en producción, nombrando siempre el proyecto con `--remote=<ref>` (sin `--remote`, la CLI 3 trabaja contra la base de datos **local**):

   ```
   supabase db push --remote=<ref-dev> --dry-run
   supabase db push --remote=<ref-dev>
   supabase db push --remote=<ref-prod> --dry-run
   supabase db push --remote=<ref-prod>
   ```

   En Windows se ejecuta como `npx supabase …` si la CLI no está instalada.

- Las migraciones se suben al repositorio con el código que las necesita, en el mismo commit.
- **Nunca se edita una migración ya aplicada.** Para deshacer un cambio, se crea otra migración que lo revierte.
- Si la base de datos tiene cambios hechos a mano en el panel, primero `supabase db pull --remote=<ref>` para capturarlos.
- **Cambios compatibles hacia atrás:** primero se añade lo nuevo (columna, tabla), se despliega la app que lo usa y solo después, en otra migración, se quita lo viejo. Así la versión anterior de la app sigue funcionando si hay que volver atrás.
- Los comandos los ejecuta el usuario en su terminal, con `supabase login` hecho. El agente escribe la migración y propone los comandos.

## Copias de seguridad

- **Plan gratuito:** Supabase no hace copias automáticas. Programa en el servidor una copia diaria con `cron` (o `launchd` en el Mac):

  ```
  supabase db dump --remote="$DB_URL" -f roles.sql --role-only
  supabase db dump --remote="$DB_URL" -f schema.sql
  supabase db dump --remote="$DB_URL" -f data.sql --use-copy --data-only
  ```

  Necesita Docker. `$DB_URL` es secreta: en una variable de entorno, nunca en el repositorio.
- **Planes de pago:** copias diarias en el panel (Database → Backups) y, si hace falta, recuperación a un momento exacto (PITR).
- **Los archivos de Storage no entran en la copia de la base de datos:** cópialos aparte.
- Guarda varias copias fuera del servidor (otro disco o la nube) y borra las antiguas.
- **Prueba a restaurar** de vez en cuando en el proyecto de desarrollo:

  ```
  psql --single-transaction --variable ON_ERROR_STOP=1 --file roles.sql --file schema.sql --command 'SET session_replication_role = replica' --file data.sql --dbname "$DB_URL_DEV"
  ```

- Haz una copia justo antes de aplicar una migración en producción.

## Saber cuándo algo falla

- **Servidor:** contenedores con `restart: unless-stopped` y health check. Logs de Nginx con `docker compose logs`, limitados con `logging: { driver: json-file, options: { max-size: "10m", max-file: "3" } }`.
- **Caídas:** un monitor de disponibilidad (por ejemplo Uptime Kuma en otro contenedor) que compruebe la URL pública cada minuto y avise por Telegram o correo.
- **Errores de la app:** captura `FlutterError.onError` y `PlatformDispatcher.instance.onError` y guárdalos en una tabla de errores con RLS que solo permita insertar (nadie puede leerla desde la app). Sin datos personales en los mensajes.
- **Supabase:** revisa los logs del panel (API, Auth, Postgres) y los avisos de Security y Performance Advisor tras cada migración.

## Actualizar y volver atrás

- **Cada versión es una imagen con etiqueta** (`<app>:1.4.0` o el hash del commit), nunca solo `latest`. Conserva las últimas tres.
- **Desplegar:** verificar (`flutter analyze`, `flutter test`), aplicar antes las migraciones que necesite la versión, construir la imagen, cambiar la etiqueta en `compose.yaml` y `docker compose up -d`. Comprueba la URL pública después.
- **Volver atrás:** poner la etiqueta anterior y `docker compose up -d`. Como las migraciones son compatibles hacia atrás, la base de datos no se toca.
- **Caché del navegador:** Nginx sirve `index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js` y `version.json` con `Cache-Control: no-cache`, para que los usuarios reciban la versión nueva al recargar.
- Cada despliegue a producción queda anotado: versión, fecha y migraciones aplicadas (en el plan del proyecto o en las releases de GitHub).
