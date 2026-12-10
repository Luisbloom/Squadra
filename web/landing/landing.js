// Landing de escritorio: entradas al hacer scroll, la convocatoria, la carta
// del visitante y el paso a la app Flutter (que no se carga hasta entonces).
(function () {
  var landing = document.getElementById('landing');

  // Entrar: arranca Flutter y quita la landing cuando la app ya pinta.
  var arrancada = false;
  function entrar() {
    if (arrancada) return;
    arrancada = true;
    var app = document.createElement('script');
    app.src = 'flutter_bootstrap.js';
    document.body.appendChild(app);
    landing.classList.add('saliendo');
    setTimeout(function () { window.scrollTo(0, 0); landing.remove(); }, 450);
  }
  landing.querySelectorAll('[data-entrar]').forEach(function (b) { b.addEventListener('click', entrar); });

  // Enlaces internos sin tocar el hash: con hash, al recargar se abriría la app.
  landing.querySelectorAll('a[href^="#"]').forEach(function (a) {
    a.addEventListener('click', function (e) {
      e.preventDefault();
      var destino = a.hasAttribute('data-arriba') ? landing : document.querySelector(a.getAttribute('href'));
      if (a.hasAttribute('data-arriba')) window.scrollTo({ top: 0, behavior: 'smooth' });
      else if (destino) destino.scrollIntoView({ behavior: 'smooth' });
    });
  });

  // Convocatoria: Voy / No voy cambia el color del campo y una palabra.
  var conv = landing.querySelector('.l-convocatoria');
  var palabra = conv.querySelector('[data-palabra]');
  var textos = { '': 'Vienes', voy: 'Contamos contigo', novoy: 'Otra vez será' };
  conv.querySelectorAll('.l-respuesta button').forEach(function (b) {
    b.addEventListener('click', function () {
      var r = b.getAttribute('aria-pressed') === 'true' ? '' : b.dataset.respuesta;
      conv.dataset.respuesta = r;
      conv.querySelectorAll('.l-respuesta button').forEach(function (o) {
        o.setAttribute('aria-pressed', String(o.dataset.respuesta === r));
      });
      palabra.parentNode.firstChild.textContent = r ? 'Sábado, 18:00. ' : 'Sábado, 18:00. ¿';
      palabra.textContent = textos[r];
      palabra.nextSibling.textContent = r ? '.' : '?';
    });
  });

  // La carta del visitante.
  var form = landing.querySelector('.l-formulario');
  var carta = landing.querySelector('.l-carta');
  var nombres = { POR: 'Portero', CIE: 'Cierre', ALA: 'Ala', PIV: 'Pívot' };
  function pintar() {
    var d = form.elements;
    var dorsal = Math.min(99, Math.max(1, parseInt(d.dorsal.value, 10) || 1));
    carta.querySelector('[data-carta="pos"]').textContent = d.pos.value;
    carta.querySelector('[data-carta="dorsal"]').textContent = dorsal;
    carta.querySelector('[data-carta="nombre"]').textContent = d.nombre.value.trim() || 'Tu nombre';
    carta.querySelector('[data-carta="detalle"]').textContent = (d.mvp.checked ? 'MVP · ' : '') + nombres[d.pos.value] + ' · Liga de invierno';
    carta.classList.toggle('mvp', d.mvp.checked);
  }
  form.addEventListener('input', pintar);
  form.addEventListener('change', pintar);

  // Entradas escalonadas, una vez, al aparecer.
  var piezas = landing.querySelectorAll('.l-entra');
  if (!('IntersectionObserver' in window)) {
    piezas.forEach(function (p) { p.classList.add('visto'); });
    return;
  }
  var vista = new IntersectionObserver(function (entradas) {
    entradas.forEach(function (e) {
      if (e.isIntersecting) { e.target.classList.add('visto'); vista.unobserve(e.target); }
    });
  }, { threshold: 0.15 });
  piezas.forEach(function (p) { vista.observe(p); });
})();
