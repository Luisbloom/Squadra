// deno test supabase/functions/_compartido/recibo_pdf_test.ts
import { euros, reciboPdf } from "./recibo_pdf.ts";

function assert(condicion: unknown, mensaje = "Comprobación fallida"): asserts condicion {
  if (!condicion) throw new Error(mensaje);
}

const datos = {
  numero: "R-20261209-0F8E11CC",
  fecha: "2026-12-09T17:30:00Z",
  importe_centimos: 123450,
  concepto: "Inscripción (liga) € «oro» 漢",
  equipo: "Ribera del Tormes FS",
  temporada: "Liga de invierno 2026-27",
  pagador: "Lucía Peña",
  metodo: "tarjeta",
};

// Un carácter por byte (TextDecoder("latin1") es windows-1252 y cambiaría 0x80),
// así las posiciones coinciden con las del archivo.
const pdf = reciboPdf(datos);
const texto = Array.from(pdf, (b) => String.fromCharCode(b)).join("");

Deno.test("euros en formato español", () => {
  assert(euros(123450) === "1.234,50 €", euros(123450));
  assert(euros(5) === "0,05 €", euros(5));
});

Deno.test("la tabla xref apunta al principio de cada objeto", () => {
  assert(texto.startsWith("%PDF-1.4\n%âãÏÓ\n"));
  const inicio = Number(/startxref\n(\d+)\n%%EOF\n$/.exec(texto)![1]);
  assert(texto.slice(inicio).startsWith("xref\n0 8\n"), "startxref");
  const entradas = texto.slice(inicio).split("\n").slice(3, 10);
  entradas.forEach((linea, i) => {
    const posicion = Number(linea.slice(0, 10));
    assert(texto.slice(posicion).startsWith(`${i + 1} 0 obj\n`), `objeto ${i + 1}`);
  });
});

Deno.test("la longitud del contenido es exacta", () => {
  const m = /<< \/Length (\d+) >>\nstream\n/.exec(texto)!;
  const desde = m.index + m[0].length;
  assert(texto.slice(desde + Number(m[1])).startsWith("endstream"), "Length");
});

Deno.test("tildes y euro en WinAnsi, paréntesis escapados y lo que no cabe como ?", () => {
  assert(texto.includes("(Inscripción \\(liga\\) \u0080 «oro» ?) Tj"), "concepto");
  assert(texto.includes("(Lucía Peña) Tj"), "pagador");
  assert(texto.includes("(1.234,50 \u0080) Tj"), "importe");
  assert(texto.includes("(Tarjeta \\(Stripe, modo de prueba\\)) Tj"), "método");
  assert(texto.includes("09/12/2026, 18:30"), "fecha en Madrid");
});
