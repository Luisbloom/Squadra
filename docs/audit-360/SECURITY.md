# Seguridad

## Producción revisada en solo lectura

Todo se consultó con `supabase db query --remote --read-only` y `supabase db advisors --remote`. Ninguna consulta modificó producción.

| Comprobación | Resultado |
|---|---|
| Tablas sin RLS en `public` y `storage` | Ninguna |
| Permisos de `anon` sobre tablas o funciones de `public` | Ninguno |
| Tablas de `privado` accesibles para `anon` o `authenticated` | Ninguna |
| Funciones `SECURITY DEFINER` sin `search_path` fijo | Ninguna |
| `SECURITY DEFINER` en `public` | Ninguna para `authenticated`: las 5 de avisos push pasaron a `privado` el 09/12 (H-01). `agenda_por_token`, `reservar_push` y `finalizar_push` solo para `service_role`. `rls_auto_enable` para nadie |
| Buckets | `documentos-temporada` privado, 10 MB, PDF/JPEG/PNG. `fotos-perfil` privado, 96 KB, solo JPEG |
| Políticas de Storage | Fotos: cada usuario solo escribe `<su uid>.jpg` y lee las de perfiles que puede ver. Documentos: subir y borrar pasan por `privado.permitir_cambio_archivo`, y descargar exige una ficha visible |
| Security Advisor | 1 aviso de contraseñas filtradas (H-02) y 4 de `search_path` (H-20); los 5 de `SECURITY DEFINER` (H-01) se corrigieron el 09/12 |

### Separación entre equipos

- Todas las políticas `SELECT` filtran por `temporada_id in (select privado.mis_temporadas(...))` desde H-21 (antes, `privado.mi_rol(temporada_id)` por fila). Es una función `SECURITY DEFINER` que lee `miembros` con `auth.uid()`.
- `leer_perfiles` y `leer_foto_perfil` usan `EXISTS` sobre `miembros` y `perfiles`. Como esa subconsulta también pasa por RLS, solo se ven los perfiles de quien comparte temporada contigo.
- **Comprobado con tráfico real.** En las pruebas de carga, el perfil `curioso_sin_permiso` intentó leer la agenda de otro equipo y crear actividades en él. Solo en la carga de 1.000 usuarios fueron 1.110 escrituras ajenas.
  - **0 filas filtradas y 0 escrituras aceptadas**: la métrica `acceso_indebido` dio 0 en todas las ejecuciones.
  - Las escrituras recibieron `403` («No perteneces a esta temporada»). Las 4 que no fueron `403` recibieron `504` porque el pool de conexiones estaba agotado y se rechazaron antes de ejecutarse.

## Edge Functions

| Función | Autenticación | Observaciones |
|---|---|---|
| `pagar-con-tarjeta` | JWT del usuario (`quienLlama`) | El importe se valida en la BD contra el mostrado al jugador. Solo acepta claves `sk_test_`/`rk_test_`. Usa `Idempotency-Key`. **H-08 corregido** (vuelta) |
| `stripe-webhook` | Firma HMAC de Stripe | Comparación en tiempo constante, tolerancia de 5 min, solo `eur` con importe entero positivo. La confirmación es idempotente (`recibo_tarjeta.sql`) |
| `avisos` | JWT | Los destinatarios los calcula la BD y solo se envía si quien llama es el autor o el responsable. Sin límite propio: **H-03** se corrige en la BD |
| `push`, `recordatorios` | Secreto del cron en Vault (`x-squadra-cron`) | Sin el secreto devuelve 401 (comprobado en producción). Solo se envía a una lista cerrada de servicios push (evita SSRF) |
| `calendario` | Token aleatorio de 64 caracteres hexadecimales | Formato validado; si no, 404. Se puede regenerar y se borra al salir del equipo |
| `eliminar-cuenta` | JWT del usuario | Borra sus archivos con la API de Storage y después llama a `eliminar_cuenta`. Añadida el 04/12 |
| `recibo` | JWT del usuario | Solo quien pagó descarga su recibo en PDF (`datos_recibo`). Añadida el 09/12 |
| `segundo-paso` | JWT, también sin el segundo paso confirmado | Código de verificación por correo; la base de datos decide si vale. Añadida el 10/12 |
| `admin` | JWT con `aal2` de un administrador | Borrados de cuentas y temporadas; cada acción queda en el registro. Añadida el 10/12 |

## Correo (Resend)

- La clave solo existe en los secretos de las Edge Functions.
- La `Idempotency-Key` es estable por aviso, destinatario y asunto.
- El HTML escapa `&`, `<` y `>`. El contenido dinámico (nombres, conceptos) sale de la BD.
- Que Resend acepte el envío no significa que llegue: el estado se guarda como `aceptado`, `rechazado` o `incierto` y la app nunca dice «entregado».
- Los correos salen de `avisos.lmpablos.com`, verificado en Resend con SPF y DKIM. El DMARC de `lmpablos.com` (`p=quarantine` desde el 10/12) también cubre el subdominio. Desde 2026-12-04 ese subdominio también recibe correo: `privacidad@avisos.lmpablos.com`.

## Secretos

- **En el código** (`git grep`): `sk_`, `whsec_`, `re_`, JWT de `service_role`, `AIza…` y claves PEM. Solo aparecen plantillas `REEMPLAZAR` en `.env.example` y una clave RSA que `fcm_test.ts` genera al vuelo.
- **En todo el historial** (`git log -p --all -G`): lo mismo, sin ningún secreto real.
- **Ficheros sensibles que alguna vez hayan estado en Git** (`.env`, `google-services.json`, `adminsdk`, `.jks`, `cuentas_prueba`): ninguno.
- **Dependencias:** OSV-Scanner sobre `pubspec.lock` no encuentra ninguna vulnerabilidad conocida en los 127 paquetes.
- **App:** solo lleva la clave publicable de Supabase.
  - `google-services.json` está en `.gitignore`. Sus claves de Firebase son públicas por diseño; la de Android está restringida desde el 04/12 al paquete `com.lmpablos.squadra` y a la huella de su certificado.

## Web

- **Antes** (`curl -I`): solo `nosniff` y `strict-origin-when-cross-origin`.
- **Después de desplegar `web/_headers`:** además `X-Frame-Options: DENY`, `frame-ancestors 'none'` y HSTS de un año.

## Riesgos residuales

1. ~~Resend gratuito tiene un tope de 100 correos al día~~: desde el 10/12 la app no pide más de 30 al día por cuenta ni 60 en total.
2. ~~Sin CSP completa en la web~~: publicada el 10/12.
3. H-02: se puede usar una contraseña filtrada.
4. El JWT de Supabase dura 15 minutos desde el 10/12. Sacar a alguien de un equipo no cierra su sesión, pero RLS corta su acceso en la siguiente petición, porque `mi_rol` se consulta cada vez.
5. ~~No se ha hecho prueba de intrusión manual~~: el 09/12 y el 10/12 se atacó la demo local (64 llamadas de intrusión, escaneo 360 y 58 inyecciones SQL), todo rechazado. La APK no se ha analizado por separado.
