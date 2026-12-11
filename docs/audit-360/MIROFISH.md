# MiroFish

**No se instaló.** Lo decidió el usuario al empezar la auditoría, tras explicarle que MiroFish necesita la API de un modelo de lenguaje de pago por uso, y eligió «perfiles sintéticos sin IA».

## Por qué no aporta aquí

- MiroFish es un simulador multiagente que llama a un LLM por agente y por paso. No genera tráfico HTTP, así que haría falta un adaptador a k6 en cualquier caso.
- El comportamiento de los usuarios de Squadra es muy acotado y se conoce por el código:
  - abrir la app;
  - ver la agenda;
  - responder «Voy» o «No voy»;
  - ver la carta;
  - el cuerpo técnico, además, mira la caja y crea actividades.
  Un modelo de lenguaje no descubriría acciones que la app no tiene.
- El coste y la falta de reproducibilidad del LLM no compensan frente a perfiles con semilla fija.

## Sustituto: perfiles sintéticos reproducibles

[`tests/performance/perfiles.json`](../../tests/performance/perfiles.json) define 4 tipos de usuario. Cada uno tiene su peso, sus pausas y la probabilidad de cada acción.

| Tipo | Peso | Pausa entre acciones | Comportamiento |
|---|---|---|---|
| `jugador_habitual` | 55 % | 2–6 s | Siempre mira la agenda. Responde un 35 % de las veces (con doble toque en el 10 %) y mira la carta un 30 % |
| `jugador_ocasional` | 25 % | 5–15 s | Mira la agenda y responde poco |
| `cuerpo_tecnico` | 12 % | 3–8 s | Agenda, caja (80 %) y crea actividades (10 %, solo si su cargo lo permite) |
| `curioso_sin_permiso` | 8 % | 1–3 s | Intenta leer y escribir en la temporada de otro equipo |

Cómo se usan:
- `escenario.js` elige el perfil con un generador congruencial con semilla `VU × 7919 + iteración`, así que dos ejecuciones con los mismos parámetros hacen la misma secuencia.
- No hay ninguna llamada a un LLM por usuario ni por petición, así que se pueden simular miles de usuarios gratis.
- Incluye comportamientos humanos imperfectos: doble pulsación, respuestas cambiadas, acciones sin permiso y abandono (iteraciones que salen sin escribir nada).

Quedaron fuera de k6, porque necesitan recorridos de navegador o de varias sesiones:
- **sesión caducada en mitad de una operación:** cubierta después con la prueba de widget de `puerta_cuenta_test` (un diálogo abierto se cierra al terminar la sesión, H-13) y con los recorridos de Playwright del 10-11/12 (sesión cerrada en otra pestaña);
- **cambio de permisos durante la sesión:** RLS consulta el cargo en cada petición, así que quitar a alguien de un equipo le corta el acceso en la siguiente (ver [SECURITY.md](SECURITY.md));
- **conexión lenta:** sin probar.

Ver [PENDING.md](PENDING.md).
