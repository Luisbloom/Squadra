# Pendiente y acciones que necesitan autorización

## Desplegado en producción (2026-12-03, con tu autorización)

1. **Las 3 migraciones:** `20261204090000_limites_e_indices`, `20261204100000_rls_por_conjunto` y `20261204110000_agenda_por_actividad`.
   - Antes y después se sacó la huella de visibilidad de cada usuario real en las 15 tablas (`equivalencia_rls.sql` dentro de una transacción con `rollback`).
   - Las 14 tablas son idénticas. `temporadas` solo cambia por la columna nueva `ultima_actividad`, con las mismas 17 filas.
   - Antes de sustituir funciones se comprobó que eran idénticas en local y en producción (salvo saltos de línea).
2. **La Edge Function `pagar-con-tarjeta`** (H-08).
3. **La web** (Cloudflare Pages `squadra-club`, commit 678148b). El `main.dart.js` publicado tiene el mismo md5 que el local, y `X-Frame-Options`, `frame-ancestors` y HSTS ya se sirven.

**Falta, si quieres:** una APK nueva con H-07, H-09, H-10 y H-12. La APK instalada sigue funcionando, sin esas mejoras.

**Efecto del límite de H-03 en tus pruebas:** cada pasada de `test/supabase/recorrido_real_test.dart` crea 4 temporadas con la cuenta `prueba.responsable`. Contra producción solo podrá pasarse **una vez al día**. En la pila local se puede repetir envejeciendo esas altas (`update miembros set incorporado_el = incorporado_el - interval '1 day'` de las cuentas `prueba.*`).

## Lo haces tú en un panel

- **H-02:** *Supabase → Authentication → Policies →* activar la protección de contraseñas filtradas. Según la documentación de Supabase, requiere plan Pro.
- **Resend:** verificar un dominio propio (SPF, DKIM y DMARC) para poder escribir a cualquier destinatario. Hoy, con `onboarding@resend.dev`, Resend solo entrega a la dueña de la clave.
- **Firebase:** restringir la clave de API de `google-services.json` al paquete `com.lmpablos.squadra` en *Google Cloud Console → Credenciales*.

## Problemas confirmados sin corregir

| Id | Por qué no se ha corregido ya | Qué haría falta |
|---|---|---|
| H-12 (resto) | Lo principal está corregido. Esto es menor | En el menú, filtrar el próximo partido en el servidor (`fecha >= hoy`, `limit 1`). Ignorar el primer `conectada` si hay una lectura en curso |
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
