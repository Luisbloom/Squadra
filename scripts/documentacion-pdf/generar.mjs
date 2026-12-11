// Genera documentacion/*.pdf a partir del Markdown: Markdown → HTML maquetado → PDF con Chrome sin interfaz.
// Dos pasadas: la primera sitúa cada capítulo en su página y la segunda escribe esos números en el índice.
// Uso: npm install && node generar.mjs [RECORRIDO DOCUMENTACION BITACORA_IA]
import { marked } from 'marked';
import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { pathToFileURL, fileURLToPath } from 'node:url';
import path from 'node:path';

const aqui = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(aqui, '../..');
const raiz = path.join(repo, 'documentacion');
const url = (p) => pathToFileURL(p).href;
const chrome = [
  process.env.CHROME,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/google-chrome',
].find((c) => c && existsSync(c));
const github = 'https://github.com/Luisbloom/Squadra/blob/main/';

const documentos = {
  RECORRIDO: { titulo: 'Recorrido de uso', lema: 'La aplicación pantalla a pantalla, de la web pública al panel de administración.' },
  DOCUMENTACION: { titulo: 'Documentación técnica', lema: 'Arquitectura, datos, seguridad, pagos, despliegue y pruebas.' },
  BITACORA_IA: { titulo: 'Bitácora de uso de la IA', lema: 'Cómo se ha usado la inteligencia artificial para construir Squadra.' },
};
const elegidos = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(documentos);

const escapar = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const slug = (t) => t.toLowerCase().trim().replace(/<[^>]+>/g, '').replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s/g, '-');
const fuente = (familia, archivo, peso) =>
  `@font-face{font-family:'${familia}';src:url('${url(path.join(repo, 'recursos/fuentes', archivo))}');font-weight:${peso};}`;

function html(nombre, { titulo, lema }, paginas) {
  let md = readFileSync(path.join(raiz, `${nombre}.md`), 'utf8');
  md = md.replace(/^# [^\n]*\n/, ''); // el título va en la portada
  md = md.replace(/^## Índice\n[\s\S]*?(?=\n---|\n## )/m, ''); // el índice se genera aparte, con páginas
  const capitulos = [];
  const r = new marked.Renderer();
  r.heading = ({ tokens, depth }) => {
    const texto = marked.Parser.parseInline(tokens);
    const id = slug(texto);
    if (depth !== 2) return `<h${depth} id="${id}">${texto}</h${depth}>`;
    const [, numero, resto] = texto.match(/^(\d+)\.\s*(.*)$/) || [null, String(capitulos.length + 1), texto];
    capitulos.push({ id, numero, texto: resto });
    return `<h2 id="${id}"><span class="num">${numero.padStart(2, '0')}</span><span style="vertical-align: middle">${resto}</span></h2>`;
  };
  r.code = ({ text, lang }) =>
    lang === 'mermaid' ? `<pre class="mermaid">${text}</pre>` : `<pre><code>${escapar(text)}</code></pre>`;
  r.image = ({ href, text }) => {
    const movil = /-390\.png$|\/3[23]-movil|movil/.test(href);
    return `<figure class="${movil ? 'movil' : ''}"><img src="${href}" alt="${escapar(text)}"><figcaption>${text}</figcaption></figure>`;
  };
  r.paragraph = function ({ tokens }) {
    const contenido = this.parser.parseInline(tokens);
    return contenido.startsWith('<figure') ? contenido : `<p>${contenido}</p>`;
  };
  r.link = function ({ href, tokens }) {
    let destino = href;
    if (/^[A-Z_]+\.md/.test(href)) destino = href.replace('.md', '.pdf');
    else if (href.startsWith('../')) destino = github + href.slice(3);
    else if (href.startsWith('capturas/')) destino = github + 'documentacion/' + href;
    return `<a href="${destino}">${this.parser.parseInline(tokens)}</a>`;
  };
  // Las tablas cortas no se parten entre páginas; las largas sí, con la cabecera repetida.
  const cuerpo = marked.parse(md, { renderer: r, gfm: true }).replace(/<table>([\s\S]*?)<\/table>/g, (t, dentro) =>
    (dentro.match(/<tr>/g) || []).length <= 11 ? `<table class="corta">${dentro}</table>` : t);
  const corte = cuerpo.indexOf('<h2');
  const presentacion = cuerpo.slice(0, corte).replace(/<hr>/g, '');
  const capitulosHtml = cuerpo.slice(corte);
  const logo = url(path.join(repo, 'recursos/imagenes/marca-squadra.png'));
  const foto = url(path.join(repo, 'web/landing/img/portada.webp'));

  return `<!doctype html><html lang="es"><head><meta charset="utf-8">
<base href="${url(raiz)}/">
<title>Squadra · ${titulo}</title>
<style>
${fuente('Anton', 'Anton-Regular.ttf', 400)}
${fuente('Barlow', 'Barlow-Regular.ttf', 400)}
${fuente('Barlow', 'Barlow-Medium.ttf', 500)}
${fuente('Barlow', 'Barlow-SemiBold.ttf', 600)}
${fuente('Barlow', 'Barlow-Bold.ttf', 700)}
:root { --fondo:#14171C; --superficie:#1B1E24; --oro:#E8C25A; --oro-oscuro:#8A6A12; --tinta:#1D222B; --gris:#5E6673; --linea:#DDE1E6; }
@page {
  size: A4; margin: 24mm 18mm 20mm;
  @top-left { content: "SQUADRA  ·  ${titulo.toUpperCase()}"; font: 600 7.5pt Barlow; letter-spacing: .8pt; color: #8A909A; vertical-align: bottom; padding-bottom: 4mm; border-bottom: .6pt solid #E3E6EA; }
  @top-right { content: "squadra.lmpablos.com"; font: 500 7.5pt Barlow; color: #8A909A; vertical-align: bottom; padding-bottom: 4mm; border-bottom: .6pt solid #E3E6EA; }
  @bottom-left { content: "Luis Miguel Pablos Orge  ·  Diciembre de 2026"; font: 500 7.5pt Barlow; color: #8A909A; }
  @bottom-right { content: counter(page) " / " counter(pages); font: 700 8pt Barlow; color: #14171C; }
}
@page portada { margin: 0; @top-left { content: none; border: 0; } @top-right { content: none; border: 0; } @bottom-left { content: none; } @bottom-right { content: none; } }
* { box-sizing: border-box; }
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { margin: 0; font: 400 10.2pt/1.55 Barlow, sans-serif; color: var(--tinta); }
.portada, .contraportada { page: portada; width: 210mm; height: 297mm; position: relative; overflow: hidden; background: var(--fondo); color: #F3F1EA; break-after: page; }
.portada .foto { position: absolute; inset: 0; background: url('${foto}') center 30% / cover; opacity: .55; }
.portada .velo { position: absolute; inset: 0; background: linear-gradient(180deg, rgba(20,23,28,.55) 0%, rgba(20,23,28,.15) 35%, rgba(20,23,28,.92) 68%, #14171C 100%); }
.portada .dentro { position: absolute; inset: 0; padding: 22mm 20mm; display: flex; flex-direction: column; }
.marca-sup { display: flex; align-items: center; gap: 4mm; font: 400 15pt Anton; letter-spacing: 1.5pt; }
.marca-sup img { width: 14mm; height: 14mm; border-radius: 3mm; }
.portada h1 { margin: auto 0 0; font: 400 76pt/0.95 Anton; letter-spacing: 1pt; color: var(--oro); }
.portada .doc { margin-top: 5mm; font: 600 24pt/1.15 Barlow; color: #fff; }
.portada .lema { margin-top: 3mm; font: 400 12.5pt/1.4 Barlow; color: #C9CDD3; max-width: 140mm; }
.portada .barra { margin: 10mm 0 8mm; width: 28mm; height: 1.6mm; background: var(--oro); border-radius: 1mm; }
.portada dl { display: grid; grid-template-columns: repeat(4, auto); gap: 2mm 10mm; margin: 0; justify-content: start; }
.portada dt { font: 600 7pt Barlow; letter-spacing: 1.2pt; text-transform: uppercase; color: var(--oro); }
.portada dd { margin: 0; font: 500 10pt Barlow; color: #E7E9EC; }
.contraportada { break-before: page; break-after: auto; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6mm; }
.contraportada img { width: 30mm; height: 30mm; border-radius: 6mm; }
.contraportada b { font: 400 30pt Anton; letter-spacing: 2pt; color: var(--oro); }
.contraportada span { font: 500 11pt Barlow; color: #AEB3BA; }
.presentacion { break-after: page; }
.listo .contraportada ~ div, .listo .contraportada ~ svg { display: none; }
.presentacion + h2 { margin-top: 0; }
h2 + p { break-before: avoid; }
.etiqueta { font: 700 8pt Barlow; letter-spacing: 1.6pt; text-transform: uppercase; color: var(--oro-oscuro); margin: 0 0 2mm; }
.presentacion > h2, .titulo-indice { font: 400 26pt/1.1 Anton; color: var(--fondo); margin: 0 0 6mm; letter-spacing: .3pt; }
.intro { font-size: 11pt; color: #2E3440; border-left: 1.2mm solid var(--oro); padding: 1mm 0 1mm 5mm; margin: 0 0 12mm; }
.intro p { margin: 0 0 3mm; } .intro ul { margin: 0; padding-left: 5mm; }
.indice { list-style: none; margin: 0; padding: 0; columns: ${capitulos.length > 9 ? 2 : 1}; column-gap: 10mm; }
.indice li { break-inside: avoid; display: flex; align-items: baseline; gap: 3mm; padding: 2.1mm 0; border-bottom: .5pt solid #E8EAEE; font: 500 10.2pt Barlow; }
.indice .n { font: 400 11pt Anton; color: var(--oro-oscuro); min-width: 7mm; }
.indice a { color: var(--tinta); text-decoration: none; border: 0; flex: 1; }
.indice .p { font: 700 9.5pt Barlow; color: var(--gris); }
h2 { break-after: avoid; break-inside: avoid; display: block; margin: 12mm 0 7mm; padding-bottom: 4mm; border-bottom: .8mm solid var(--oro); font: 400 22pt/1.15 Anton; color: var(--fondo); letter-spacing: .3pt; }
h2 .num { display: inline-block; vertical-align: middle; margin-right: 4mm; min-width: 13mm; height: 13mm; line-height: 13mm; text-align: center; padding: 0 2mm; border-radius: 2.5mm; background: var(--fondo); color: var(--oro); font: 400 16pt Anton; }
h3 { font: 700 12.5pt Barlow; color: var(--fondo); margin: 7mm 0 2.5mm; break-after: avoid; }
h3::before { content: ""; display: inline-block; width: 2.2mm; height: 2.2mm; background: var(--oro); border-radius: .5mm; margin-right: 2.5mm; vertical-align: .4mm; }
h4 { font: 700 10.5pt Barlow; margin: 5mm 0 2mm; break-after: avoid; }
p { margin: 0 0 3.2mm; orphans: 3; widows: 3; }
ul, ol { margin: 0 0 3.5mm; padding-left: 6mm; } li { margin: .8mm 0; } li::marker { color: var(--oro-oscuro); }
strong { font-weight: 700; color: #11151B; }
a { color: #6E540D; text-decoration: none; border-bottom: .3pt solid #CFB36A; }
code { font: 8.6pt Consolas, 'Cascadia Mono', monospace; background: #F1F2F4; padding: 0 .6mm; border-radius: .8mm; color: #2A2F38; }
pre { background: #F4F5F7; border: .5pt solid var(--linea); border-left: 1mm solid var(--oro); border-radius: 1.5mm; padding: 3.5mm 4mm; white-space: pre-wrap; font-size: 8.4pt; line-height: 1.45; break-inside: avoid; }
pre code { background: none; padding: 0; }
pre.mermaid { background: none; border: 0; padding: 0; text-align: center; }
pre.mermaid svg { max-width: 100% !important; max-height: 175mm; width: auto; height: auto; }
table { border-collapse: separate; border-spacing: 0; width: 100%; font-size: 8.9pt; line-height: 1.4; margin: 3mm 0 5mm; border: .5pt solid var(--linea); border-radius: 2mm; overflow: hidden; }
th { background: var(--fondo); color: #F3F1EA; font: 600 8.4pt Barlow; letter-spacing: .3pt; text-align: left; padding: 2.2mm 2.6mm; }
td { padding: 2mm 2.6mm; border-top: .5pt solid var(--linea); vertical-align: top; }
tr:nth-child(even) td { background: #F8F9FA; }
tr { break-inside: avoid; } table.corta { break-inside: avoid; }
body { counter-reset: figura; }
figure { display: inline-block; width: 100%; margin: 4mm 0 6mm; text-align: center; break-inside: avoid; counter-increment: figura; }
figure img { display: block; margin: 0 auto; max-width: 100%; max-height: 84mm; border-radius: 2mm; border: .5pt solid #CDD2D8; box-shadow: 0 1.2mm 3.5mm rgba(20,23,28,.16); }
figure.movil img { max-height: 112mm; }
figcaption { margin-top: 2.6mm; font: 500 8.6pt Barlow; color: var(--gris); }
figcaption::before { content: "Figura " counter(figura) ".  "; font-weight: 700; color: var(--fondo); }
hr { display: none; }
blockquote { margin: 0 0 4mm; padding: 2mm 4mm; border-left: 1mm solid var(--oro); background: #FBF7EA; }
</style></head><body>
<section class="portada"><div class="foto"></div><div class="velo"></div><div class="dentro">
  <div class="marca-sup"><img src="${logo}" alt="">SQUADRA</div>
  <h1>SQUADRA</h1>
  <div class="doc">${titulo}</div>
  <div class="lema">${lema}</div>
  <div class="barra"></div>
  <dl><dt>Proyecto</dt><dt>Autor</dt><dt>Fecha</dt><dt>Web</dt>
  <dd>Temporada de Club</dd><dd>Luis Miguel Pablos Orge</dd><dd>11 de diciembre de 2026</dd><dd>squadra.lmpablos.com</dd></dl>
</div></section>
<section class="presentacion">
  <h1 class="titulo-indice">Presentación</h1>
  <div class="intro">${presentacion}</div>
  <h1 class="titulo-indice">Contenido</h1>
  <ol class="indice">${capitulos.map((c) => `<li><span class="n">${c.numero.padStart(2, '0')}</span><a href="#${c.id}">${c.texto}</a><span class="p">${paginas?.[c.id] ?? ''}</span></li>`).join('')}</ol>
</section>
${capitulosHtml}
<section class="contraportada"><img src="${logo}" alt=""><b>SQUADRA</b><span>La temporada de tu club, en un solo sitio · squadra.lmpablos.com</span></section>
<script src="${url(path.join(aqui, 'node_modules/mermaid/dist/mermaid.min.js'))}"></script>
<script>mermaid.initialize({ startOnLoad: false, theme: 'neutral', fontFamily: 'Barlow', er: { minEntityHeight: 26, minEntityWidth: 70, entityPadding: 6, fontSize: 15, nodeSpacing: 14, rankSpacing: 60 } }); mermaid.run().finally(() => document.body.classList.add('listo'));</script>
</body></html>`;
}

function imprimir(nombre, contenido) {
  const salidaHtml = path.join(aqui, `${nombre}.html`);
  writeFileSync(salidaHtml, contenido);
  execFileSync(chrome, ['--headless=new', '--disable-gpu', '--allow-file-access-from-files', '--no-pdf-header-footer',
    '--virtual-time-budget=20000', `--print-to-pdf=${path.join(raiz, `${nombre}.pdf`)}`, url(salidaHtml)], { stdio: 'ignore' });
}

async function paginasDeCapitulos(nombre) {
  const pdf = await getDocument({ data: new Uint8Array(readFileSync(path.join(raiz, `${nombre}.pdf`))), verbosity: 0 }).promise;
  // Cada enlace del índice es un destino interno con el id del capítulo: su página es la del capítulo.
  const paginas = {};
  for (let n = 1; n <= pdf.numPages; n++) {
    for (const a of await (await pdf.getPage(n)).getAnnotations()) {
      if (typeof a.dest !== 'string') continue;
      const destino = await pdf.getDestination(a.dest);
      if (destino) paginas[decodeURIComponent(a.dest)] ??= (await pdf.getPageIndex(destino[0])) + 1;
    }
  }
  return { paginas, total: pdf.numPages };
}

for (const nombre of elegidos) {
  const datos = documentos[nombre];
  imprimir(nombre, html(nombre, datos));
  const { paginas } = await paginasDeCapitulos(nombre);
  imprimir(nombre, html(nombre, datos, paginas));
  const comprobacion = await paginasDeCapitulos(nombre);
  const descuadre = Object.keys(paginas).filter((id) => paginas[id] !== comprobacion.paginas[id]);
  console.log(`PDF ${nombre}: ${comprobacion.total} páginas${descuadre.length ? `, índice descuadrado en ${descuadre.join(', ')}` : ''}`);
}
