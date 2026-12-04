// Puente entre Flutter y la API Web Push del navegador. El service worker vive
// en push/ para no chocar con ningún otro que registre la web.
(() => {
  const admitido = window.isSecureContext && "serviceWorker" in navigator &&
    "PushManager" in window && "Notification" in window;
  const alcance = () => new URL("push/", document.baseURI).href;

  async function registro() {
    const reg = await navigator.serviceWorker.register("push/worker.js", { scope: "push/" });
    if (reg.active) return reg;
    const worker = reg.installing || reg.waiting;
    if (!worker) throw new Error("Los avisos no están disponibles.");
    await new Promise((listo, fallo) => {
      function cambio() {
        if (worker.state === "activated") listo();
        if (worker.state === "redundant") fallo(new Error("No se pudo activar el servicio de avisos."));
      }
      worker.addEventListener("statechange", cambio);
      cambio();
    });
    return reg;
  }

  async function actual() {
    const reg = await navigator.serviceWorker.getRegistration(alcance());
    return reg?.scope === alcance() ? reg.pushManager.getSubscription() : null;
  }

  window.squadraPush = {
    admitido,
    permisoDenegado: () => admitido && Notification.permission === "denied",
    // La suscripción actual como JSON ({endpoint, keys: {p256dh, auth}}), o "".
    async actual() {
      const sub = await actual();
      return sub ? JSON.stringify(sub.toJSON()) : "";
    },
    async suscribir(clave) {
      if (await Notification.requestPermission() !== "granted") {
        throw new Error("Has bloqueado las notificaciones de Squadra en este navegador.");
      }
      const reg = await registro();
      const previa = await reg.pushManager.getSubscription();
      if (previa) await previa.unsubscribe();
      const cruda = Uint8Array.from(atob(clave.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
      const sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: cruda });
      return JSON.stringify(sub.toJSON());
    },
    async cancelar() {
      const sub = await actual();
      if (sub) await sub.unsubscribe();
    },
  };
})();
