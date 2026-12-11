// Puerta de entrada. Va en un archivo propio para que la política de
// seguridad (CSP) no tenga que permitir scripts en línea.
// - /         la landing, siempre (con o sin sesión).
// - /entrar   la app: acceso, o el club si ya hay sesión.
// - /alta     la app abriendo la ficha de inscripción.
(function () {
  var ruta = location.pathname.replace(/\/+$/, '');
  if (ruta === '/entrar' || ruta === '/alta') {
    var app = document.createElement('script');
    app.src = '/flutter_bootstrap.js';
    app.async = true;
    document.body.appendChild(app);
    return;
  }
  // Lo que llega a la raíz con parámetros es para la app: confirmación de
  // correo, Google, recuperar contraseña, invitaciones (#/unirse/…), avisos y
  // enlaces antiguos. También la app instalada (PWA) de antes del cambio.
  var forzada = location.search === '?landing';
  var instalada = matchMedia('(display-mode: standalone)').matches;
  if (!forzada && (location.search || location.hash || instalada)) {
    location.replace('/entrar' + location.search + location.hash);
    return;
  }
  var css = document.createElement('link');
  css.rel = 'stylesheet';
  css.href = '/landing/landing.css';
  css.onload = function () {
    document.body.style.backgroundColor = '#14171c';
    document.getElementById('landing').hidden = false;
  };
  document.head.appendChild(css);
  var js = document.createElement('script');
  js.src = '/landing/landing.js';
  document.body.appendChild(js);
})();
