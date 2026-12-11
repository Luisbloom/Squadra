# Costes y límites

**Coste real actual: 0 €.** Todos los servicios están en sus planes gratuitos y la auditoría no ha contratado nada.

Los precios son de las páginas oficiales consultadas el 2026-12-03. Pueden cambiar: hay que comprobarlos antes de decidir.

| Servicio | Plan actual | Límites que importan | Siguiente plan |
|---|---|---|---|
| Supabase | Gratuito | 500 MB de BD, 5 GB de egress, 50.000 MAU, 200 conexiones de Realtime, 500.000 invocaciones de funciones y 1 GB de Storage. El proyecto se pausa tras 1 semana sin actividad | Pro, desde unos 25 $/mes, con cuotas mayores y cobro por exceso |
| Resend | Gratuito | 3.000 correos al mes y **100 al día** (día UTC). Los recibidos también cuentan | Pro: 20 $/mes por 50.000 correos, sin tope diario |
| Cloudflare Pages | Gratuito | Tráfico de la web estática sin coste | — |
| Firebase Cloud Messaging | Gratuito | Sin coste por mensaje | — |
| Stripe | Modo prueba | Sin cobros reales (el código solo acepta `sk_test_`) | Comisión por cobro si algún día se activa el modo real |

## Qué hará subir el coste primero (estimado, ver [SCALABILITY.md](SCALABILITY.md))

1. **Resend, 100 correos al día.** Es el límite más cercano.
   - Un equipo nuevo invita a unos 15 jugadores, y cada cuota y cada recibo de tarjeta también mandan un correo.
   - Con unos 5 equipos activos el mismo día se llega al tope. Desde el 10/12 la app no pide más de 60 correos al día en total (30 por cuenta), así que deja margen para los de Auth, los recibos y los recordatorios; pasado ese tope, la invitación o la cuota se crean igual y la app ofrece compartir el código.
2. **Egress de Supabase, 5 GB al mes.** Se alcanza con unos 7.000 usuarios registrados. Las recargas por Realtime ya son de una sola actividad (H-12 corregido), así que apenas lo adelantan.
3. **Realtime, 200 conexiones.** Unos 100–200 usuarios con la app abierta a la vez.
4. **Tamaño de BD, 500 MB.** Unos 60.000 usuarios-temporada.

## Medidas que no cuestan dinero

- **H-12 (hecho):** menos lecturas repetidas, lo que significa menos egress y menos CPU.
- Los límites de H-03 y el tope de correos del 10/12 evitan que una sola cuenta agote Resend.
- Revisar *Usage* en el panel de Supabase a mitad de mes ([MONITORING.md](MONITORING.md)).

**Las pruebas de esta auditoría no han generado ningún coste:** todas se hicieron en local, sin correos ni cobros, con solo 5 consultas de lectura y 2 ejecuciones del advisor contra producción.
