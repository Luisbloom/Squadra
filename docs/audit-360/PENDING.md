# Pendiente y acciones que necesitan autorización

## Desplegado en producción (2026-12-03, con tu autorización)

1. **Las 3 migraciones:** `20261204090000_limites_e_indices`, `20261204100000_rls_por_conjunto` y `20261204110000_agenda_por_actividad`.
   - Antes y después se sacó la huella de visibilidad de cada usuario real en las 15 tablas (`equivalencia_rls.sql` dentro de una transacción con `rollback`).
   - Las 14 tablas son idénticas. `temporadas` solo cambia por la columna nueva `ultima_actividad`, con las mismas 17 filas.
   - Antes de sustituir funciones se comprobó que eran idénticas en local y en producción (salvo saltos de línea).
2. **La Edge Function `pagar-con-tarjeta`** (H-08).
3. **La web** (Cloudflare Pages `squadra-club`, commit 678148b). El `main.dart.js` publicado tiene el mismo md5 que el local, y `X-Frame-Options`, `frame-ancestors` y HSTS ya se sirven.

**Desplegado el 2026-12-04:**
- la migración `20261204120000_eliminar_cuenta` y la función `eliminar-cuenta` (parte legal, ver `docs/legal/PLAN.md`);
- la web desde `main` (`7ec2058`);
- una APK nueva con H-07, H-09, H-10 y H-12.

**También el 2026-12-04, en la web (`c7fe883`) y en otra APK:** H-11, H-13, H-14 y el resto de H-12.

**Efecto del límite de H-03 en tus pruebas:** cada pasada de `test/supabase/recorrido_real_test.dart` crea 4 temporadas con la cuenta `prueba.responsable`. Contra producción solo podrá pasarse **una vez al día**. En la pila local se puede repetir envejeciendo esas altas (`update miembros set incorporado_el = incorporado_el - interval '1 day'` de las cuentas `prueba.*`).

## Lo haces tú en un panel

- **H-02: descartado.** La protección de contraseñas filtradas requiere el plan Pro de Supabase y el proyecto no usará planes de pago.
- ~~**Resend:** verificar un dominio propio~~. Hecho: `avisos.lmpablos.com` tiene SPF y DKIM verificados y el DMARC de `lmpablos.com`. Desde 2026-12-04 también recibe `privacidad@avisos.lmpablos.com`.
- ~~**Firebase:** restringir la clave de API~~. Hecho el 2026-12-04: en el proyecto `squadra-3f03d`, la clave de Android solo admite `com.lmpablos.squadra` con la SHA-1 del certificado de firma. Falta comprobar en la APK que los avisos siguen llegando. Si fallan, se vuelve a «Ninguno» en *Credenciales*.

- **SMTP propio en Supabase Auth (gratis, con Resend):** sin él, los correos de alta y de recuperación no llegan a usuarios externos. Los pasos están en `docs/plan.md` → «Pendiente del usuario».

## Problemas confirmados sin corregir

| Id | Por qué no se ha corregido ya | Qué haría falta |
|---|---|---|
| ~~H-12 (resto), H-11, H-13, H-14~~ | Corregidos y publicados el 2026-12-04 (ver FINDINGS) | — |
| H-03 (residual) | Aceptado. El plan gratuito de Resend (100 correos al día) es menor que lo que permiten los límites por cuenta. Si se llega al tope, los correos de ese día quedan `rechazado` y la app sigue funcionando. No se pasará a un plan de pago | — |

## Pruebas que no se han ejecutado

- **Carga contra Supabase alojado:** prohibido por las normas de la auditoría y descartado por el usuario. La capacidad del plan gratuito está **estimada**, no medida (ver [SCALABILITY.md](SCALABILITY.md)).
- **Pico de 2.500 usuarios y niveles de 2.500, 5.000 y 10.000:** no se pasó de 1.000 porque ese nivel ya mostraba degradación antes de optimizar, y en este PC el generador y el servidor comparten CPU. Con el mismo PC no darían una medida fiable.
- **Aguante largo (15 min o más):** solo se hicieron ejecuciones de 3–4 min.
- **Recorrido visual de todas las pantallas con navegador o emulador (Playwright, Flutter Driver):** no se hizo en esta pasada. Los tests de widgets (138) cubren los flujos. Los recorridos de Chrome que ya existen están en `scripts/demo-local.ps1 -Chrome`.
- **Stripe con Stripe CLI y Resend real:** no hubo envíos ni cobros. Se usan los tests de Node con proveedores simulados (6 pruebas) y los SQL de idempotencia del recibo.
- **Resiliencia ante 429/500 de proveedores externos:** cubierta por código y tests unitarios (backoff de la cola push, estado `incierto` de los correos), no con fallos provocados de extremo a extremo.
- **`test/supabase/demo.sql`:** falla en la demo local porque sus datos se tocaron a mano. Para pasarlo hay que regenerar la demo con `scripts/demo-local.ps1`, lo que borra los datos locales.
