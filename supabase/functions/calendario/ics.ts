// Genera la agenda de una temporada en formato iCalendar (RFC 5545), con las
// horas en Europe/Madrid para que Google Calendar y el iPhone las coloquen bien.

export type ActividadIcs = {
  id: string;
  titulo: string;
  categoria: string;
  fecha: string; // AAAA-MM-DD
  inicio: string; // HH:MM[:SS]
  fin: string | null;
  convocatoria: string | null;
  pabellon: string | null;
  direccion: string | null;
  notas: string | null;
  convocado: boolean;
};

export type AgendaIcs = {
  temporada: string;
  equipo: string;
  actividades: ActividadIcs[];
};

const CATEGORIAS: Record<string, string> = {
  entrenamiento: "Entrenamiento",
  partido: "Partido",
  reunion: "Reunión",
  desplazamiento: "Desplazamiento",
};

// Sin hora de fin: un partido ocupa hora y media; lo demás, una hora.
const DURACION_MINUTOS: Record<string, number> = { partido: 90 };

const ZONA_MADRID = [
  "BEGIN:VTIMEZONE",
  "TZID:Europe/Madrid",
  "BEGIN:DAYLIGHT",
  "TZOFFSETFROM:+0100",
  "TZOFFSETTO:+0200",
  "TZNAME:CEST",
  "DTSTART:19700329T020000",
  "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU",
  "END:DAYLIGHT",
  "BEGIN:STANDARD",
  "TZOFFSETFROM:+0200",
  "TZOFFSETTO:+0100",
  "TZNAME:CET",
  "DTSTART:19701025T030000",
  "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU",
  "END:STANDARD",
  "END:VTIMEZONE",
];

/// Escapa un texto para un valor de iCalendar.
export function escapar(texto: string): string {
  return texto
    .replace(/\\/g, "\\\\")
    .replace(/;/g, "\\;")
    .replace(/,/g, "\\,")
    // Cualquier salto (también un \r suelto) se escapa: si no, un título
    // podía colar propiedades o eventos en el calendario de todo el equipo.
    .replace(/\r\n|\r|\n/g, "\\n")
    // deno-lint-ignore no-control-regex
    .replace(/[\u0000-\u001f\u007f]/g, "");
}

/// Parte las líneas de más de 75 octetos sin cortar un carácter UTF-8.
export function plegar(linea: string): string {
  const codificador = new TextEncoder();
  const trozos: string[] = [];
  let actual = "";
  let octetos = 0;
  for (const caracter of linea) {
    const tam = codificador.encode(caracter).length;
    const limite = trozos.length === 0 ? 75 : 74; // la continuación empieza con un espacio
    if (octetos + tam > limite) {
      trozos.push(actual);
      actual = "";
      octetos = 0;
    }
    actual += caracter;
    octetos += tam;
  }
  trozos.push(actual);
  return trozos.join("\r\n ");
}

/// Fecha y hora locales (sin zona) en formato iCalendar, sumando minutos.
function local(fecha: string, hora: string, minutos = 0): string {
  const [a, m, d] = fecha.split("-").map(Number);
  const [h, min] = hora.split(":").map(Number);
  const instante = new Date(Date.UTC(a, m - 1, d, h, min + minutos));
  const dos = (n: number) => String(n).padStart(2, "0");
  return `${instante.getUTCFullYear()}${dos(instante.getUTCMonth() + 1)}${dos(instante.getUTCDate())}` +
    `T${dos(instante.getUTCHours())}${dos(instante.getUTCMinutes())}00`;
}

function utc(instante: Date): string {
  return instante.toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
}

export function generarIcs(agenda: AgendaIcs, ahora = new Date()): string {
  const lineas = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//Squadra//Agenda del equipo//ES",
    "CALSCALE:GREGORIAN",
    "METHOD:PUBLISH",
    `X-WR-CALNAME:${escapar(`${agenda.equipo} · ${agenda.temporada}`)}`,
    "X-WR-TIMEZONE:Europe/Madrid",
    "REFRESH-INTERVAL;VALUE=DURATION:PT1H",
    "X-PUBLISHED-TTL:PT1H",
    ...ZONA_MADRID,
  ];
  for (const a of agenda.actividades) {
    const fin = a.fin
      ? local(a.fecha, a.fin)
      : local(a.fecha, a.inicio, DURACION_MINUTOS[a.categoria] ?? 60);
    const lugar = [a.pabellon, a.direccion].filter((v) => v && v.trim()).join(", ");
    const descripcion = [
      CATEGORIAS[a.categoria] ?? a.categoria,
      a.categoria === "partido" && a.convocado ? "Estás en la convocatoria." : null,
      a.convocatoria ? `Convocatoria a las ${a.convocatoria.slice(0, 5)}.` : null,
      a.notas,
    ].filter(Boolean).join("\n");
    lineas.push(
      "BEGIN:VEVENT",
      `UID:${a.id}@squadra`,
      `DTSTAMP:${utc(ahora)}`,
      `DTSTART;TZID=Europe/Madrid:${local(a.fecha, a.inicio)}`,
      `DTEND;TZID=Europe/Madrid:${fin}`,
      `SUMMARY:${escapar(a.titulo)}`,
      `DESCRIPTION:${escapar(descripcion)}`,
      ...(lugar ? [`LOCATION:${escapar(lugar)}`] : []),
      `CATEGORIES:${escapar(CATEGORIAS[a.categoria] ?? a.categoria)}`,
      "END:VEVENT",
    );
  }
  lineas.push("END:VCALENDAR");
  return lineas.map(plegar).join("\r\n") + "\r\n";
}
