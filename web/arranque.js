// Puerta de entrada. Va en un archivo propio para que la política de
// seguridad (CSP) no tenga que permitir scripts en línea.
// - /            la landing, siempre (con o sin sesión).
// - cualquier otra dirección es la app, que pone la suya (/entrar, /alta,
//   /temporadas, /temporada/<id>/<sección>, /mi-cuenta, /unirse/<código>…).
(function () {
  if (location.pathname !== '/') {
    var app = document.createElement('script');
    app.src = '/flutter_bootstrap.js';
    app.async = true;
    document.body.appendChild(app);
    return;
  }
  // Lo que llega a la raíz con datos es para la app:
  // - enlaces antiguos con almohadilla (/#/temporada/…, /#/unirse/…) pasan a
  //   su dirección limpia;
  // - Google, confirmación de correo y recuperar contraseña (?code=…, #error…)
  //   van al acceso conservándolos;
  // - la app instalada (PWA) de antes del cambio también.
  var forzada = location.search === '?landing';
  var instalada = matchMedia('(display-mode: standalone)').matches;
  if (!forzada && location.hash.indexOf('#/') === 0) {
    location.replace(location.hash.slice(1) + location.search);
    return;
  }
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
