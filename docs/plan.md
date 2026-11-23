# Plan · Squadra

Variante 4, «Temporada de Club», del enunciado de `docs/requisitos.md`, que manda sobre este plan. Replanificado el 23 de noviembre de 2026 tras revisar el trabajo anterior.

## Punto de partida (23/11/2026)

- Hechos por Codex y con tests: arranque, cuenta, temporadas, invitaciones y equipo, agenda (con suscripción Realtime ya escrita).
- Se verificaron contra un PostgreSQL local, **no contra el proyecto Supabase real**. Auth, Realtime y Storage reales están sin probar.
- El SQL se conserva: lectura por RLS, toda escritura por funciones `security definer` (`public.*` llama a `privado.*`), reparto con redondeo en `privado.guardar_gasto`, vista `saldos`, bucket privado `documentos-temporada` de 10 MB y Realtime sobre `temporadas.revision_agenda`. El esquema remoto coincide con `supabase/migrations/` y las cuatro migraciones constan en el historial.
- Se quitó la portada de club de muestra (jugadores, jornada y clasificación inventados).
- El diseño actual es genérico y se rehace en los módulos 2 y 3.

## Módulos

| Hecho | Módulo | Comprobación |
| --- | --- | --- |
| [x] | 1. Auditoría y limpieza: quitar la portada, cerrar avisos de seguridad, historial de migraciones, recorrido real contra Supabase | Crear temporada, invitar, correo equivocado y correcto, cambiar cargo, archivar y reactivar, actividad, en Chrome y Android contra Supabase |
| [x] | 2. Dirección de diseño: maquetas de las pantallas clave en móvil y escritorio | Aprobación del usuario |
| [x] | 3. Tema y pantallas existentes con el nuevo diseño | Capturas a 390 y 1440 px, teclado abierto, texto al 200 %, tests al día |
| [x] | 4. Agenda en directo | Dos sesiones reales: alta, cambio de pabellón y baja sin recargar; reconexión; guardar tras archivar o bajar de cargo |
| [x] | 5. Gastos y repartos (`lib/gastos/`) | 10 € → 3,34 / 3,33 / 3,33 y se conserva al reabrir; 20 € con 19,99 € rechazado sin registros parciales; filtros; doble envío |
| [x] | 6. Balance (`lib/balance/`) | Ejemplo de 150 €: +80, −25, −55; suma cero; «Debe recibir», «Debe aportar», «Al día» |
| [ ] | 7. Documentos privados (`lib/documentos/`) | PDF/JPEG/PNG ≤ 10 MB con progreso, reintento sin fichas rotas, descarga legítima y rechazo a cuenta ajena |
| [ ] | 8. Entrega: semilla de demo, pruebas contra Supabase, README y guion de demo | Seguir el README desde cero |
| [ ] | 9. Demo final con dos sesiones y revisión de diseño y código | Guion completo; elegir ampliación opcional |

## Criterios de aceptación → módulo

| Criterio | Módulo |
| --- | --- |
| Crear temporada y quedar como responsable | 1 |
| Código emitido para otro correo rechazado y sigue disponible | 1 |
| Aceptación doble simultánea → una membresía | 1, 8 |
| Un editor añade actividad y otra sesión la ve | 4 |
| Lector actualiza una actividad directamente contra Supabase → rechazado | 8 |
| 10 € entre tres → 3,34 / 3,33 / 3,33 | 5 |
| 20 € con reparto de 19,99 € → rechazado sin registros parciales | 5, 8 |
| Ejemplo de 150 € con saldos +80 / −25 / −55 | 6 |
| Cuenta ajena descarga un archivo → rechazado | 7, 8 |
| Archivar con un formulario abierto → mensaje y agenda intacta | 4 |
| Variante 4: la capitana cambia el pabellón y el jugador lo ve; 10 € entre tres jugadores se conserva al reabrir | 4, 5 |

## Decisiones

- Responsable = propietario. Entrenador y capitán = editores. Jugador = lector.
- La agenda escucha `UPDATE` en su fila de `temporadas` (un disparador sube `revision_agenda` en cada alta, cambio o baja) y vuelve a consultar las actividades. Así Realtime respeta la RLS de `temporadas` sin publicar la tabla de actividades.
- Escrituras solo por funciones de base de datos: validan rol, autoría, archivo y datos en la misma transacción.
- Commits pequeños en español, uno o varios por módulo verificado.
- La protección de contraseñas filtradas de Supabase Auth requiere el plan Pro; se deja desactivada.
- Las ampliaciones opcionales se eligen en el módulo 9.

## Diseño (rehecho el 23/11/2026: «noche de partido»)

El usuario rechazó dos direcciones por demasiado simples. La actual se basa en referencias reales (LaLiga, FotMob, OneFootball, el concepto MATCHDAY de Dtail Studio) y en las fotografías originales de fútbol sala del club (`recursos/imagenes`, generadas para Squadra): fondo azul marino de pabellón de noche, granate de las equipaciones para las acciones (`#B5174A`, marcas `#F2385F`), dorado del parqué para cifras y lo que se recibe (`#E8A75C`). Cabeceras con foto a sangre, velo azul y borde inferior en diagonal con franja granate (`FondoFoto` en `lib/tema/pista.dart`); la foto cambia con un fundido según la sección. Tarjeta de próximo partido con escudos enfrentados, hora de marcador inclinada y cuenta atrás (`lib/agenda/proximo_partido.dart`). Anton para titulares y cifras, Barlow para el texto. Portátil (≥ 900 px): acceso a pantalla partida, menú lateral de secciones, tarjetas en cuadrícula. A partir de 1100–1200 px, tres columnas como FotMob: en la ficha, un resumen fijo a la derecha (próximo partido, tu saldo, plantilla, últimos gastos; `lib/temporadas/resumen_temporada.dart`) y en Mis temporadas la columna «Lo próximo» con las siguientes actividades de todas las temporadas activas. Las animaciones se anulan con «reducir movimiento».

## Verificación del módulo 4

Contra Supabase real (`test/supabase/recorrido_real_test.dart`): otra sesión recibe por Realtime el alta, el cambio de pabellón y la baja de una actividad y vuelve a leer la agenda. En los tests de widget (`test/agenda/recorrido_agenda_test.dart`): el jugador ve altas, cambios y bajas sin refrescar, la agenda se vuelve a leer al reconectar y un formulario abierto conserva el borrador y avisa si la temporada se archiva o el cargo baja mientras se edita.

## Verificación del módulo 5

`lib/gastos/reparto.dart` calcula sin interfaz el reparto igual (céntimos sobrantes por orden de selección, la misma regla que `privado.guardar_gasto`), valida el personalizado y formatea euros. `test/gastos/reparto_test.dart` cubre 10 € → 3,34 / 3,33 / 3,33, sumas exactas en cientos de combinaciones y el rechazo de 19,99 € sobre 20 €. `test/gastos/recorrido_gastos_test.dart`: el entrenador reparte 10 € entre tres jugadores sin duplicar el envío, el personalizado no se envía hasta cuadrar, al reabrir se conserva el orden, filtros por categoría y pagador, detalle y escritura oculta al jugador. Contra Supabase real: el reparto se guarda en orden, 19,99 € se rechaza al crear y al editar sin dejar registros parciales y el jugador no puede borrar ni tocar `repartos` directamente. La semilla carga los gastos del ejemplo del enunciado (120 € y 30 €) y la vista `saldos` da +80 / −25 / −55.

## Verificación del módulo 6

`lib/balance/balance.dart` calcula sin interfaz pagado, asignado y saldo por miembro y comprueba que la suma es cero. `test/balance/balance_test.dart`: ejemplo del enunciado (150 €; +80, −25, −55), variante 4 (el entrenador paga 10 € para tres jugadores), sin gastos y sumas cero con muchos repartos. `test/balance/panel_balance_test.dart`: la pantalla muestra «Debes aportar 25,00 €», los saldos con signo y las etiquetas «Debe recibir», «Debe aportar» y «Al día». Contra Supabase real, el cálculo en Dart coincide con la vista `saldos`.

## Cuentas de prueba

`supabase/demo/cuentas.sql` crea, con el correo ya confirmado: `lucia@squadra.test` (responsable), `ana@squadra.test` (capitana), `marcos@squadra.test` (jugador) y `nora@squadra.test` (ajena). `test/supabase` usa sus propias cuentas `prueba.*@squadra.test` para no llenar la demo. `supabase/demo/semilla.sql` crea la temporada compartida «Liga de invierno 2026-27» con actividades y la privada «Torneo de Navidad» de Ana. La contraseña está en `configuracion/cuentas_prueba.json`, fuera del repositorio.

## Verificación del módulo 1

`test/supabase/recorrido_real_test.dart` usa los servicios de la app contra el proyecto real (se activa con `SQUADRA_SUPABASE=1`). Pasa: crear temporada como responsable; código de Ana rechazado para Marcos y aún pendiente; aceptación simultánea de Ana con una sola membresía; Lucía recibe por Realtime el alta y el cambio de pabellón de Ana; actualización directa de Marcos rechazada sin cambiar la actividad; cambio de cargo aplicado en la siguiente escritura; recorte de fechas rechazado; temporada archivada legible y sin escritura; reactivación.

`test/agenda/cliente_en_directo_test.dart` fallaba de vez en cuando porque su servidor falso respondía después de cerrar el socket. Corregido en el propio test.

## Pendiente del usuario

- **Antes del módulo 8 (entrega y demo):** volver a activar «Confirm email» en Supabase → Authentication → Providers → Email. Está desactivada solo durante el desarrollo; sin ella, cualquiera podría registrarse con el correo de otro y aceptar su invitación.

- Añadir en Supabase → Authentication → URL Configuration las direcciones `squadra://auth/callback` y `http://localhost:5301/` (solo afecta al enlace de recuperación de contraseña): https://supabase.com/dashboard/project/yjajovrwnpobcwxffhsz/auth/url-configuration

## Pendiente de diseño (23/11/2026, sesión cortada)

- El usuario prefiere el formato oscuro y le gustan los estilos «Pizarra» y «Cromos (FIFA)» de https://claude.ai/artifact/94gYyFqPtvUfQ8Lmu9Gie7, pero no cómo quedaron.
- En curso: seis maquetas nuevas, tres de cromos (creador de plantilla sobre la pista, menú tipo FUT, cartas oro/plata/bronce según el saldo) y tres de pizarra (tablero magnético, análisis táctico de televisión con flechas de quién paga a quién, carpeta del entrenador). El generador a medias está en `.taste-skill/ejemplos/gen2.py`: le faltan el CSS de cada modelo (`EXTRA`) y las secciones.
- Después: construir en Flutter la dirección elegida y seguir con el módulo 7 (documentos).
