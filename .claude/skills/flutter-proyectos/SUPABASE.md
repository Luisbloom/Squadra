# Proyectos con Supabase

Carga también las skills `supabase` y `supabase-postgres-best-practices`.

## Cambios en la base de datos

- **Al empezar**, escribe el SQL en `supabase/schema.sql`, de forma que se pueda ejecutar varias veces (`if not exists`, `drop policy if exists`, `on conflict`, `create or replace`), y pide al usuario que lo pegue en el SQL Editor.
- **Con datos reales**, cada cambio es una migración con historial (`supabase migration new` + `supabase db push`): ver [PRODUCCION.md](PRODUCCION.md).
- Si el agente tiene el servidor MCP de Supabase: `apply_migration` pide una confirmación que la extensión de VS Code no puede mostrar, así que queda rechazada; en una sesión de terminal sí aparece. Inténtalo como mucho una vez; comprueba el resultado con consultas de lectura (`execute_sql` con `select`, `list_tables`) y con `get_advisors`. No uses `execute_sql` para aplicar cambios de esquema que otra herramienta tiene bloqueados.
- Si no lo tiene, pide al usuario que revise en el panel las tablas creadas y los avisos de Security Advisor.

## Seguridad

- RLS activado en todas las tablas de `public`.
- Una política por operación, con `to authenticated` y la condición de dueño: `(select auth.uid()) = user_id`.
- Las políticas `update` llevan `USING` y `WITH CHECK`, para que nadie pueda cambiar el dueño de una fila.
- Las funciones `security definer` van en un esquema privado, con `set search_path = ''` y `revoke execute` a `public`, `anon` y `authenticated`.
- Nunca uses `user_metadata` para decidir permisos: el usuario puede editarlo.
- Si una tabla creada por SQL no responde desde la app, revisa los `GRANT` para `authenticated`.

## Usuarios

- Usuarios y contraseñas los gestiona Supabase Auth. No guardes contraseñas en tablas propias.
- Los datos de la app de cada usuario van en `public.perfiles` (id = `auth.users.id`), creada por un trigger `after insert on auth.users`.
- Login con OAuth (Google): `signInWithOAuth`; en web, puerto fijo y `usePathUrlStrategy()`; en Android, enlace de vuelta en el `AndroidManifest.xml`.
- Cada URL desde la que se usa la app (localhost, túnel, dominio de Tailscale) debe estar en las Redirect URLs de Supabase.

## Archivos

- Las imágenes van a un bucket de Storage con `allowed_mime_types` de imagen y `file_size_limit`. La tabla guarda solo la ruta.
- Políticas de Storage por carpeta del usuario: `(storage.foldername(name))[1] = (select auth.uid())::text`. Sustituir un archivo (`upsert`) necesita políticas de insert, select y update.

## Cliente Flutter

- `Supabase.initialize(url:, publishableKey:)` con la clave `sb_publishable_...`. Nunca la clave secreta ni la `service_role` en la app.
- Toda la comunicación con Supabase en una clase de servicio, para poder sustituirla por una falsa en los tests.
- Guarda primero en Supabase y cambia la pantalla solo si ha ido bien; si falla, avisa sin perder datos.
