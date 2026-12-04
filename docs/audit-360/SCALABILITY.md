# Capacidad y crecimiento

Hay tres tipos de cifra en este documento: **medida** (sale de una prueba), **estimada** (sale de una cuenta con supuestos que se dicen) y **sin verificar** (no hay datos).

## Capacidad medida (pila local, un PC, generador en la misma máquina)

| | Valor | Tipo |
|---|---|---|
| Usuarios simultáneos con pausas humanas, sin degradación | **1.000** (p95 de 60 ms, 0 % de errores) con 10.000 usuarios registrados | Medida |
| Peticiones por segundo atendidas con carga realista | **290** | Medida |
| Peticiones por segundo al saturar (sin pausas) | ≈ 260–275 | Medida |
| Dónde empieza la degradación | Antes de optimizar, entre 500 y 1.000 usuarios. Después no se ha encontrado hasta 1.000 | Medida |
| Primer cuello de botella | Pool de conexiones de PostgREST (10) y el tiempo de BD de la agenda. Al final, la CPU del propio PC | Medida |
| Comportamiento al saturar | `504` rápido y sin escrituras parciales. Se recupera solo en menos de 15 s | Medida |
| Usuarios por encima de 1.000 | — | **Sin verificar** |

## Supabase alojado (plan gratuito)

| Recurso | Límite del plan | Tipo |
|---|---|---|
| Base de datos | 500 MB | Documentación oficial |
| Egress (tráfico de salida) | 5 GB/mes por organización | Documentación oficial |
| Usuarios activos al mes | 50.000 | Documentación oficial |
| Realtime | 200 conexiones simultáneas, 2 M de mensajes al mes, 100 mensajes/s | Documentación oficial |
| Edge Functions | 500.000 invocaciones al mes | Documentación oficial |
| CPU | Instancia «Nano», compartida y con 0,5 GB de RAM, mucho más pequeña que este PC | Documentación oficial |
| Peticiones por segundo que soporta | — | **Sin verificar**: no se ha cargado producción |

**Consecuencia:** el primer límite del plan gratuito **no será la CPU, sino Realtime y el egress**.
- Realtime: cada usuario con la app abierta en una temporada mantiene 1–2 canales, así que unos 100–200 usuarios con la app abierta a la vez llegan al tope de 200 conexiones.
- Egress: ver abajo.

## Escenarios de crecimiento (estimados)

**Supuestos:**
- Medidos:
  - tamaño de la BD: 8,2 KB por usuario registrado. Sale de la diferencia entre 1k (32 MB) y 10k (106 MB), con 60 actividades por temporada y equipos de 16;
  - tamaño de la respuesta: 8,4 KB por petición.
- Supuestos:
  - el 30 % de los registrados entran algún día de la semana;
  - cada usuario activo abre la app 3 veces al día, con unas 3,3 peticiones por sesión. Eso da unos 28 KB por sesión. Las recargas por Realtime, que antes podían multiplicarlo varias veces, ahora son de una actividad por aviso (H-12 corregido);
  - el pico es el 10 % de los activos del día en la misma hora (antes de los partidos).

| Registrados | Activos/día | Pico de usuarios simultáneos | Tamaño de BD | Egress/mes | Primer límite |
|---|---|---|---|---|---|
| 100 | 30 | 3 | ≈ 1 MB | ≈ 0,08 GB | Ninguno |
| 1.000 | 300 | 30 | ≈ 8 MB | ≈ 0,8 GB | Ninguno |
| 10.000 | 3.000 | 300 | ≈ 82 MB | ≈ 7,6 GB | **Egress** (5 GB) y **Realtime** (200 conexiones) → plan Pro |
| 100.000 | 30.000 | 3.000 | ≈ 0,8 GB | ≈ 76 GB | Tamaño de BD (500 MB), MAU, egress → Pro con más disco. La CPU queda sin verificar |
| 1.000.000 | 300.000 | 30.000 | ≈ 8 GB | ≈ 760 GB | Todo. Haría falta otra instancia, más réplicas de lectura y quitar el resto de H-12 (el menú). Sin verificar y sin base para extrapolar |

**Cómo se calculan las columnas:**
- **Tamaño de BD:** se multiplica el tamaño por usuario. Cada temporada nueva suma una cantidad parecida, porque las temporadas archivadas se conservan.
- **Egress:** activos × 3 sesiones × 28 KB × 30 días.
- **Más allá de 10.000 registrados** no hay medida. Las cifras de esas filas son cuentas, no capacidad comprobada.

## Qué haría falta para crecer

1. **H-12** era lo que más ahorraba: releer solo lo que cambió, y no la agenda entera en todos los clientes. **Ya está hecho y desplegado.** El menú ya solo pide las actividades de hoy en adelante (2026-12-04).
2. Plan Pro (25 $/mes, ver [COST_ANALYSIS.md](COST_ANALYSIS.md)) al acercarse a unos 5.000 registrados, o antes si Realtime llega a 150 conexiones.
3. ~~**H-11:** paginar tesorería~~. Hecho el 2026-12-04: gastos, pagos, cuotas, salidas y documentos se leen por páginas de 500.
4. Medir el plan contratado de verdad con una prueba de carga autorizada en un proyecto de staging, nunca en producción.
