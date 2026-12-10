// Código de verificación por correo: para entrar (si la cuenta eligió el
// correo) o para quitar una app de verificación perdida. Acepta sesiones que
// aún no han confirmado el segundo paso; la base de datos decide el resto.
import { cors, enviarCorreo, ErrorBase, json, quienLlama, rpc } from "../_compartido/servidor.ts";

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const llamada = await quienLlama(peticion, true);
    const { accion, codigo } = await peticion.json().catch(() => ({}));
    if (!llamada.correo || !llamada.sesion) throw new ErrorBase("Vuelve a entrar.", 401);

    if (accion === "enviar" || accion === "perdi_la_app") {
      const quitarApp = accion === "perdi_la_app";
      const nuevo = await rpc<string>("preparar_codigo_correo", { p_usuario: llamada.id, p_quitar_app: quitarApp });
      const estado = await enviarCorreo({
        correo: llamada.correo,
        asunto: "Tu código de Squadra",
        texto: (quitarApp
          ? "Para entrar sin tu app de verificación y quitarla de tu cuenta, escribe este código:"
          : "Para terminar de entrar en Squadra, escribe este código:") +
          `\n\n${nuevo}\n\nCaduca en 15 minutos. Si no lo has pedido tú, cambia tu contraseña: alguien la conoce.`,
      }, `codigo-${llamada.id}-${crypto.randomUUID()}`, "seguridad");
      if (estado === "rechazado") throw new ErrorBase("No se pudo enviar el correo. Vuelve a intentarlo.", 502);
      return json({ enviado: true });
    }

    if (accion === "confirmar") {
      if (typeof codigo !== "string" || !/^\d{6}$/.test(codigo)) throw new ErrorBase("Escribe las 6 cifras.", 400);
      const resultado = await rpc<string>("confirmar_codigo_correo", {
        p_usuario: llamada.id, p_sesion: llamada.sesion, p_codigo: codigo,
      });
      const fallo = {
        incorrecto: "Código incorrecto. Revisa el último correo.",
        caducado: "El código ha caducado o has agotado los intentos. Pide otro.",
        sesion: "La sesión ha caducado. Vuelve a entrar.",
      }[resultado];
      if (fallo) throw new ErrorBase(fallo, 400);
      if (resultado === "app_quitada") {
        await enviarCorreo({
          correo: llamada.correo,
          asunto: "Se ha quitado tu app de verificación",
          texto: "Alguien ha entrado en tu cuenta de Squadra con un código enviado a este correo y ha quitado la app de verificación.\n\nSi has sido tú, actívala de nuevo en Mi perfil con tu móvil nuevo. Si no, cambia ya tu contraseña y la de este correo.",
        }, `app-quitada-${llamada.id}-${llamada.sesion}`, "seguridad");
      }
      return json({ resultado });
    }

    throw new ErrorBase("Acción no válida.", 400);
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
