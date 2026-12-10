// Puerta de entrada: landing o app Flutter. Va en un archivo propio para que
// la política de seguridad (CSP) no tenga que permitir scripts en línea.
  (function () {
    var claves = [];
    try { claves = Object.keys(localStorage); } catch (e) {}
    var conSesion = claves.some(function (k) { return k.indexOf('auth-token') !== -1; });
    // Instalada como app (PWA) se comporta como la APK: directa al login.
    var instalada = matchMedia('(display-mode: standalone)').matches;
    var limpia = !location.search && !location.hash;
    // ?landing la enseña siempre (para revisarla en cualquier pantalla).
    var forzada = location.search === '?landing';
    if (forzada || (!instalada && limpia && !conSesion)) {
      var css = document.createElement('link');
      css.rel = 'stylesheet';
      css.href = 'landing/landing.css';
      css.onload = function () {
        document.body.style.backgroundColor = '#14171c';
        document.getElementById('landing').hidden = false;
      };
      document.head.appendChild(css);
      var js = document.createElement('script');
      js.src = 'landing/landing.js';
      document.body.appendChild(js);
    } else {
      var app = document.createElement('script');
      app.src = 'flutter_bootstrap.js';
      app.async = true;
      document.body.appendChild(app);
    }
  })();

