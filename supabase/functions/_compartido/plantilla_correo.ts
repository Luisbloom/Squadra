export type TipoCorreo = "invitacion" | "cuota" | "recordatorio" | "recibo" | "seguridad";

const presentacion = {
  invitacion: { seccion: "Plantilla", titulo: "Te han invitado al equipo", accion: "Unirme al equipo" },
  cuota: { seccion: "Tesorería", titulo: "Tienes una nueva cuota", accion: "Consultar mi cuota" },
  recordatorio: { seccion: "Tesorería", titulo: "Tu cuota sigue pendiente", accion: "Revisar mi cuota" },
  recibo: { seccion: "Tesorería", titulo: "Pago confirmado", accion: "Abrir Squadra" },
  seguridad: { seccion: "Tu cuenta", titulo: "Verificación en dos pasos", accion: "Abrir Squadra" },
};

export const webSquadra = "https://squadra.lmpablos.com/";

function escapar(texto: string) {
  return texto.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

export function plantillaCorreo(asunto: string, texto: string, tipo: TipoCorreo): string {
  const { seccion, titulo, accion } = presentacion[tipo];
  const importe = tipo === "recibo" && /^Pago confirmado: ([\d.,\s]+€)$/.exec(asunto);
  // La raíz es la landing: los correos abren la app.
  let enlace = `${webSquadra}entrar`;
  const parrafos = texto.trim().split(/\r?\n\s*\r?\n/).map((parte) => {
    const corto = (tipo === "invitacion" && /^[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(parte)) ||
      (tipo === "seguridad" && /^\d{6}$/.test(parte));
    const codigo = corto ||
      (tipo === "invitacion" && /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i.test(parte));
    // El botón de la invitación abre Squadra con el código ya escrito.
    if (codigo && tipo === "invitacion") enlace = `${webSquadra}unirse/${encodeURIComponent(parte)}`;
    const estilo = corto
      ? "padding:16px;background:#f7f3e7;border-left:4px solid #e8c25a;font-family:Consolas,monospace;font-size:30px;font-weight:bold;letter-spacing:4px;"
      : codigo
      ? "padding:16px;background:#f7f3e7;border-left:4px solid #e8c25a;font-family:Consolas,monospace;word-break:break-all;"
      : "";
    return `<p style="margin:0 0 14px;font-size:16px;line-height:1.55;${estilo}">${escapar(parte).replace(/\r?\n/g, "<br>")}</p>`;
  }).join("");
  return `<!doctype html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${escapar(asunto)}</title></head>
<body style="margin:0;background:#eef0f2;font-family:Arial,Helvetica,sans-serif;color:#22262d;">
<div style="display:none;max-height:0;overflow:hidden;mso-hide:all;">${escapar(asunto)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="#eef0f2"><tr><td align="center" style="padding:24px 12px;">
<!--[if mso]><table role="presentation" width="560"><tr><td><![endif]-->
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="#ffffff" style="max-width:560px;table-layout:fixed;text-align:left;border-radius:12px;overflow:hidden;">
<tr><td bgcolor="#14171c" style="padding:22px 26px;border-bottom:4px solid #e8c25a;color:#ffffff;font-size:21px;font-weight:800;letter-spacing:2px;">SQUADRA</td></tr>
<tr><td style="padding:28px 26px 24px;overflow-wrap:anywhere;">
<p style="margin:0 0 9px;color:#585f6a;font-size:12px;letter-spacing:1px;font-weight:bold;text-transform:uppercase;">${seccion}</p>
<h1 style="margin:0 0 20px;color:#14171c;font-size:28px;line-height:1.2;">${titulo}</h1>
${importe ? `<p style="margin:0 0 18px;padding:16px;background:#eaf5ef;color:#19583c;font-size:34px;font-weight:bold;">${escapar(importe[1])}</p>` : ""}
${parrafos}
<table role="presentation" cellpadding="0" cellspacing="0" style="margin-top:22px;"><tr><td bgcolor="#e8c25a" style="border-radius:6px;mso-padding-alt:14px 20px;"><a href="${enlace}" style="display:inline-block;padding:14px 20px;color:#1a1405;font-size:16px;font-weight:bold;text-decoration:none;">${accion}</a></td></tr></table>
</td></tr></table>
<!--[if mso]></td></tr></table><![endif]-->
</td></tr></table></body></html>`;
}
