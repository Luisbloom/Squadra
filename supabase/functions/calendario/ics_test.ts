// deno test supabase/functions/calendario/ics_test.ts
function assert(condicion: unknown, mensaje = "Comprobación fallida"): asserts condicion {
  if (!condicion) throw new Error(mensaje);
}
function assertEquals(real: unknown, esperado: unknown) {
  assert(JSON.stringify(real) === JSON.stringify(esperado), `${real} ≠ ${esperado}`);
}
function assertStringIncludes(texto: string, parte: string) {
  assert(texto.includes(parte), `Falta: ${parte}`);
}
import { escapar, generarIcs, plegar } from "./ics.ts";

const agenda = {
  temporada: "Liga de invierno 2026-27",
  equipo: "Sala Sur",
  actividades: [
    {
      id: "a1",
      titulo: "Final, ida; contra CD Acacias",
      categoria: "partido",
      fecha: "2026-12-31",
      inicio: "23:00:00",
      fin: null,
      convocatoria: "22:15:00",
      pabellon: "Pabellón Norte",
      direccion: "Calle del Deporte 4",
      notas: "Equipación blanca\nLlevad agua",
      convocado: true,
    },
    {
      id: "a2",
      titulo: "Entrenamiento",
      categoria: "entrenamiento",
      fecha: "2026-07-01",
      inicio: "19:30",
      fin: "21:00",
      convocatoria: null,
      pabellon: null,
      direccion: null,
      notas: null,
      convocado: false,
    },
  ],
};

Deno.test("genera un calendario válido con la hora de Madrid", () => {
  const ics = generarIcs(agenda, new Date(Date.UTC(2026, 11, 3, 10, 0, 0)));
  assert(ics.startsWith("BEGIN:VCALENDAR\r\n"));
  assert(ics.endsWith("END:VCALENDAR\r\n"));
  assertStringIncludes(ics, "TZID:Europe/Madrid");
  assertStringIncludes(ics, "DTSTAMP:20261203T100000Z");
  // Partido sin hora de fin: hora y media, aunque cruce la medianoche.
  assertStringIncludes(ics, "DTSTART;TZID=Europe/Madrid:20261231T230000");
  assertStringIncludes(ics, "DTEND;TZID=Europe/Madrid:20270101T003000");
  assertStringIncludes(ics, "DTEND;TZID=Europe/Madrid:20260701T210000");
  assertStringIncludes(ics, "SUMMARY:Final\\, ida\\; contra CD Acacias");
  assertStringIncludes(ics, "LOCATION:Pabellón Norte\\, Calle del Deporte 4");
  assertStringIncludes(ics, "Estás en la convocatoria.");
  assertStringIncludes(ics, "Convocatoria a las 22:15.");
  assertEquals(ics.match(/BEGIN:VEVENT/g)?.length, 2);
  // Sin lugar, no hay LOCATION vacío.
  const entreno = ics.slice(ics.lastIndexOf("BEGIN:VEVENT"));
  assert(!entreno.includes("LOCATION"));
});

Deno.test("ninguna línea pasa de 75 octetos", () => {
  const largo = { ...agenda.actividades[0], notas: "Ñandú ".repeat(60) };
  const ics = generarIcs({ ...agenda, actividades: [largo] });
  const codificador = new TextEncoder();
  for (const linea of ics.split("\r\n")) {
    assert(codificador.encode(linea).length <= 75, linea);
  }
  // Al desplegar se recupera el texto original.
  assertStringIncludes(ics.replace(/\r\n /g, ""), escapar("Ñandú ".repeat(60)));
});

Deno.test("escapa y pliega sin romper caracteres", () => {
  assertEquals(escapar("a\\b;c,d\ne"), "a\\\\b\\;c\\,d\\ne");
  const plegado = plegar("é".repeat(50));
  assertEquals(plegado.replace(/\r\n /g, ""), "é".repeat(50));
});

Deno.test("un título no puede colar propiedades ni eventos (\r suelto)", () => {
  const titulo = "Entreno\rEND:VEVENT\rBEGIN:VEVENT\rURL:https://phishing.example\u0000";
  const ics = generarIcs({
    temporada: "Liga",
    equipo: "Leones",
    actividades: [{
      id: "a1", titulo, categoria: "entrenamiento", fecha: "2026-12-11", inicio: "10:00",
      fin: "11:00", convocatoria: null, pabellon: null, direccion: null, notas: null, convocado: true,
    }],
  });
  const lineas = ics.split(/\r\n|\r|\n/);
  assertEquals(lineas.filter((l) => l === "BEGIN:VEVENT").length, 1);
  assert(!lineas.some((l) => l.startsWith("URL:")), "propiedad inyectada");
  assert(!ics.includes("\u0000"), "carácter de control");
});
