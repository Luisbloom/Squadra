// Muestra los avisos de Squadra y, al pulsarlos, abre la app en su sección.
self.addEventListener("install", (evento) => evento.waitUntil(self.skipWaiting()));
self.addEventListener("activate", (evento) => evento.waitUntil(self.clients.claim()));

self.addEventListener("push", (evento) => {
  let aviso = { titulo: "Squadra", cuerpo: "Hay novedades en tu equipo.", ruta: "/" };
  try {
    aviso = { ...aviso, ...evento.data.json() };
  } catch (_) {
    // Sin datos legibles se muestra el aviso genérico.
  }
  evento.waitUntil(self.registration.showNotification(aviso.titulo, {
    body: aviso.cuerpo,
    icon: "../icons/Icon-192.png",
    badge: "../icons/Icon-192.png",
    lang: "es",
    tag: aviso.titulo,
    data: { ruta: aviso.ruta },
  }));
});

self.addEventListener("notificationclick", (evento) => {
  evento.notification.close();
  const ruta = evento.notification.data?.ruta ?? "/";
  // La raíz es la landing: sin ruta concreta, el aviso abre la app.
  const destino = new URL(ruta.startsWith("/") && ruta !== "/" ? ruta : "/entrar", self.location.origin).href;
  evento.waitUntil((async () => {
    const abiertas = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const app = new URL("../", self.location.href).href;
    for (const ventana of abiertas) {
      if (ventana.url.startsWith(app) && "focus" in ventana) {
        await ventana.navigate(destino).catch(() => {});
        return ventana.focus();
      }
    }
    return self.clients.openWindow(destino);
  })());
});
