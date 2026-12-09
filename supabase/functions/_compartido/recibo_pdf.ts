// Recibo de un pago a la caja en PDF de una página, escrito a mano: solo
// Helvetica (la llevan todos los lectores) con WinAnsiEncoding para tildes y «€».

export type DatosRecibo = {
  numero: string;
  fecha: string; // ISO
  importe_centimos: number;
  concepto: string;
  equipo: string;
  temporada: string;
  pagador: string;
  metodo: string;
};

const metodos: Record<string, string> = {
  tarjeta: "Tarjeta (Stripe, modo de prueba)",
  bizum: "Bizum",
  efectivo: "Efectivo",
  transferencia: "Transferencia",
};

export function euros(centimos: number): string {
  const [entero, decimales] = (centimos / 100).toFixed(2).split(".");
  return `${entero.replace(/\B(?=(\d{3})+(?!\d))/g, ".")},${decimales} €`;
}

function fechaMadrid(iso: string): string {
  return new Intl.DateTimeFormat("es-ES", {
    timeZone: "Europe/Madrid",
    day: "2-digit", month: "2-digit", year: "numeric",
    hour: "2-digit", minute: "2-digit",
  }).format(new Date(iso));
}

// WinAnsi coincide con Latin-1 salvo en 0x80–0x9F; de ahí solo se usan «€» y
// las comillas tipográficas. Lo demás que no cabe se cambia por «?».
const winAnsi: Record<string, number> = { "€": 0x80, "‘": 0x91, "’": 0x92, "“": 0x93, "”": 0x94, "–": 0x96, "—": 0x97 };
function bytesTexto(texto: string): number[] {
  const salida: number[] = [];
  for (const c of texto) {
    const codigo = c.codePointAt(0)!;
    const b = winAnsi[c] ?? (codigo < 0x80 || (codigo > 0x9f && codigo <= 0xff) ? codigo : 0x3f);
    if (b === 0x28 || b === 0x29 || b === 0x5c) salida.push(0x5c); // ( ) \
    salida.push(b);
  }
  return salida;
}

/// Bytes del PDF del recibo.
export function reciboPdf(d: DatosRecibo): Uint8Array<ArrayBuffer> {
  const contenido: number[] = [];
  const ascii = (s: string) => contenido.push(...new TextEncoder().encode(s));
  const op = (s: string) => ascii(s + "\n");
  const texto = (x: number, y: number, fuente: "F1" | "F2", tam: number, t: string, gris = 0.13) => {
    ascii(`BT /${fuente} ${tam} Tf ${gris} g ${x} ${y} Td (`);
    contenido.push(...bytesTexto(t));
    op(") Tj ET");
  };

  // Franja de cabecera como la de los correos: azul noche con borde dorado.
  op("0.078 0.09 0.11 rg 0 742 595 100 re f");
  op("0.91 0.55 0.15 rg 0 738 595 4 re f");
  texto(48, 780, "F2", 26, "SQUADRA", 1);
  texto(48, 760, "F1", 11, `${d.equipo} · ${d.temporada}`, 0.85);

  texto(48, 690, "F2", 22, "Recibo de pago");
  texto(48, 668, "F1", 11, `Nº ${d.numero} · ${fechaMadrid(d.fecha)}`, 0.4);

  const filas: [string, string][] = [
    ["Recibido de", d.pagador],
    ["Concepto", d.concepto],
    ["Equipo", d.equipo],
    ["Temporada", d.temporada],
    ["Forma de pago", metodos[d.metodo] ?? d.metodo],
  ];
  let y = 620;
  for (const [etiqueta, valor] of filas) {
    texto(48, y, "F1", 10, etiqueta.toUpperCase(), 0.4);
    texto(170, y, "F1", 12, valor);
    op(`0.87 g 48 ${y - 10} 499 0.6 re f`);
    y -= 32;
  }
  op(`0.96 g 48 ${y - 34} 499 50 re f`);
  texto(64, y - 16, "F2", 14, "Importe pagado");
  texto(400, y - 16, "F2", 20, euros(d.importe_centimos));

  texto(48, 90, "F1", 9, "Justificante de un pago a la caja del equipo, confirmado en Squadra.", 0.4);
  texto(48, 76, "F1", 9, "No es una factura. Los pagos con tarjeta son de prueba: no se ha cobrado dinero real.", 0.4);
  texto(48, 62, "F1", 9, "squadra.lmpablos.com", 0.4);

  const objetos = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R " +
    "/Resources << /Font << /F1 5 0 R /F2 6 0 R >> >> >>",
    null, // contenido
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
    `<< /Title (Recibo ${d.numero}) /Producer (Squadra) >>`,
  ];
  const pdf: number[] = [];
  const escribir = (s: string | number[]) =>
    pdf.push(...(typeof s === "string" ? new TextEncoder().encode(s) : s));
  // Cabecera con bytes altos: avisa de que el archivo es binario.
  escribir("%PDF-1.4\n%");
  escribir([0xe2, 0xe3, 0xcf, 0xd3, 0x0a]);
  const posiciones: number[] = [];
  objetos.forEach((o, i) => {
    posiciones.push(pdf.length);
    escribir(`${i + 1} 0 obj\n`);
    if (o === null) {
      escribir(`<< /Length ${contenido.length} >>\nstream\n`);
      escribir(contenido);
      escribir("endstream");
    } else {
      escribir(o);
    }
    escribir("\nendobj\n");
  });
  const xref = pdf.length;
  escribir(`xref\n0 ${objetos.length + 1}\n0000000000 65535 f \n`);
  for (const p of posiciones) escribir(`${String(p).padStart(10, "0")} 00000 n \n`);
  escribir(`trailer\n<< /Size ${objetos.length + 1} /Root 1 0 R /Info 7 0 R >>\nstartxref\n${xref}\n%%EOF\n`);
  return new Uint8Array(pdf);
}
