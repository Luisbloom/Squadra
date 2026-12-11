# Despliegues, acciones en paneles y pruebas no ejecutadas

## Desplegado en producción (2026-12-03, con autorización del autor)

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

**Efecto del límite de H-03 en las pruebas:** cada pasada de `test/supabase/recorrido_real_test.dart` crea 4 temporadas con la cuenta `prueba.responsable`. Contra producción solo podrá pasarse **una vez al día**. En la pila local se puede repetir envejeciendo esas altas (`update miembros set incorporado_el = incorporado_el - interval '1 day'` de las cuentas `prueba.*`).

## Acciones en los paneles de los servicios

- **H-02: descartado.** La protección de contraseñas filtradas requiere el plan Pro de Supabase y el proyecto no usará planes de pago.
- ~~**Resend:** verificar un dominio propio~~. Hecho: `avisos.lmpablos.com` tiene SPF y DKIM verificados y el DMARC de `lmpablos.com`. Desde 2026-12-04 también recibe `privacidad@avisos.lmpablos.com`.
- ~~**Firebase:** restringir la clave de API~~. Hecho el 2026-12-04: en el proyecto `squadra-3f03d`, la clave de Android solo admite `com.lmpablos.squadra` con la SHA-1 del certificado de firma. Falta comprobar en la APK que los avisos siguen llegando. Si fallan, se vuelve a «Ninguno» en *Credenciales*.

- ~~**SMTP propio en Supabase Auth**~~: hecho el 2026-12-09 con Resend y probado con un alta real (ver `docs/plan.md`).

## Problemas confirmados sin corregir

| Id | Por qué no se ha corregido ya | Qué haría falta |
|---|---|---|
| ~~H-12 (resto), H-11, H-13, H-14~~ | Corregidos y publicados el 2026-12-04 (ver FINDINGS) | — |
| ~~H-03 (residual)~~ | Cerrado el 10/12: los correos de la app tienen un tope de 30 al día por cuenta y 60 en total, por debajo de los 100 de Resend | — |

## Pruebas que no se han ejecutado

- **Carga contra Supabase alojado:** prohibido por las normas de la auditoría y descartado por el usuario. La capacidad del plan gratuito está **estimada**, no medida (ver [SCALABILITY.md](SCALABILITY.md)).
- **Pico de 2.500 usuarios y niveles de 2.500, 5.000 y 10.000:** no se pasó de 1.000 porque ese nivel ya mostraba degradación antes de optimizar, y en este PC el generador y el servidor comparten CPU. Con el mismo PC no darían una medida fiable.
- **Aguante largo (15 min o más):** solo se hicieron ejecuciones de 3–4 min.
- **Conexión lenta o inestable:** no se ha simulado (ni con k6 ni en el navegador).
- ~~**Recorrido visual de todas las pantallas con navegador**~~: hecho después de la auditoría. El 10-11/12 se pasaron 28 recorridos de Playwright en escritorio y móvil (recarga, atrás, enlaces profundos, sesión cerrada en otra pestaña e invitaciones) y el 11/12 se capturaron todas las pantallas para `documentacion/RECORRIDO.md`. Las pruebas de widget son ya 154.
- **Stripe con Stripe CLI:** no se usó. Los cobros reales en modo prueba se comprobaron a mano en Stripe y Resend (ver `docs/plan.md`, T5 y recibos en PDF), además de los tests de Node con proveedores simulados y los SQL de idempotencia del recibo.
- **Resiliencia ante 429/500 de proveedores externos:** cubierta por código y tests unitarios (backoff de la cola push, estado `incierto` de los correos), no con fallos provocados de extremo a extremo.
- ~~**`test/supabase/demo.sql`**~~: la demo local se regeneró el 2026-12-09 con `scripts/demo-local.ps1 -Probar` y pasa, junto con los otros SQL y los dos recorridos reales.
