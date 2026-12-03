# Pendiente y acciones que necesitan autorización

## Necesita tu permiso (afecta a producción)

1. **Aplicar las 2 migraciones nuevas en el Supabase real.**
   - `20261204090000_limites_e_indices.sql`: H-03, H-04, H-05 y H-07.
   - `20261204100000_rls_por_conjunto.sql`: H-21.
   - Están probadas en local con todos los tests SQL y con la comprobación de equivalencia de RLS.
   - Comando: `npx supabase db push`.
   - No borran datos, pero `crear_temporada` se sustituye. Las apps instaladas siguen funcionando porque `p_id` es opcional.
2. **Desplegar la Edge Function `pagar-con-tarjeta`** (H-08): `npx supabase functions deploy pagar-con-tarjeta`.
3. **Publicar la web** con `web/_headers` (H-06) y el cambio de `crear_temporada` (H-07). Después, comprobar las cabeceras con `curl -I https://squadra.lmpablos.com/`.
4. **APK nueva** con H-07, H-09 y H-10, si quieres esas mejoras en el móvil.

Orden recomendado: 1 → 2 → 3. La web nueva manda `p_id`, así que necesita antes la migración.

## Lo haces tú en un panel

- **H-02:** *Supabase → Authentication → Policies →* activar la protección de contraseñas filtradas. Según la documentación de Supabase, requiere plan Pro.
- **Resend:** verificar un dominio propio (SPF, DKIM y DMARC) para poder escribir a cualquier destinatario. Hoy, con `onboarding@resend.dev`, Resend solo entrega a la dueña de la clave.
- **Firebase:** restringir la clave de API de `google-services.json` al paquete `com.lmpablos.squadra` en *Google Cloud Console → Credenciales*.

## Problemas confirmados sin corregir

| Id | Por qué no se ha corregido ya | Qué haría falta |
|---|---|---|
| H-12 | Cambia cómo se refrescan 4 paneles. Con el uso previsto (15–25 personas por equipo) el coste es asumible, y hoy es el mayor riesgo de regresión de la app | Que la revisión de Realtime diga qué actividad cambió y se relea solo esa. Ignorar el primer `conectada` si hay una lectura en curso. En el menú, filtrar el próximo partido en el servidor (`fecha >= hoy`, `limit 1`) |
| H-11 | Con una temporada normal no se llega a 1.000 filas. Exige paginar 5 consultas y probarlo con datos grandes | Bucle `.range()` como `AgendaSupabase.listar`, o mover el cálculo del balance al servidor |
| H-13 | Bajo impacto | `useRootNavigator: false` en los 11 diálogos que lista el revisor |
| H-14 | Bajo impacto: el botón «Actualizar» lo resuelve | El mismo `Timer` de reconexión que ya usan `PanelAgenda` y `PanelBalance` |
| H-03 (residual) | El plan gratuito de Resend (100/día) es menor que lo que permiten los límites por cuenta | Límite global diario de invitaciones, o pasar a Resend Pro |

## Pruebas que no se han ejecutado

- **Carga contra Supabase alojado:** prohibido por las normas de la auditoría y descartado por el usuario. La capacidad del plan gratuito está **estimada**, no medida (ver [SCALABILITY.md](SCALABILITY.md)).
- **Pico de 2.500 usuarios y niveles de 2.500, 5.000 y 10.000:** no se pasó de 1.000 porque ese nivel ya mostraba degradación antes de optimizar, y en este PC el generador y el servidor comparten CPU. Con el mismo PC no darían una medida fiable.
- **Aguante largo (15 min o más):** solo se hicieron ejecuciones de 3–4 min.
- **Recorrido visual de todas las pantallas con navegador o emulador (Playwright, Flutter Driver):** no se hizo en esta pasada. Los tests de widgets (129) cubren los flujos. Los recorridos de Chrome que ya existen están en `scripts/demo-local.ps1 -Chrome`.
- **Stripe con Stripe CLI y Resend real:** no hubo envíos ni cobros. Se usan los tests de Node con proveedores simulados (6 pruebas) y los SQL de idempotencia del recibo.
- **Resiliencia ante 429/500 de proveedores externos:** cubierta por código y tests unitarios (backoff de la cola push, estado `incierto` de los correos), no con fallos provocados de extremo a extremo.
- **`test/supabase/demo.sql`:** falla en la demo local porque sus datos se tocaron a mano. Para pasarlo hay que regenerar la demo con `scripts/demo-local.ps1`, lo que borra los datos locales.
