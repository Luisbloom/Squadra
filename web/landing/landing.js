// Landing web: el paso a la app Flutter (que no se carga hasta entonces), la
// convocatoria del móvil, la carta del visitante, el menú y las entradas.
(function () {
  var landing = document.getElementById('landing');
  landing.classList.add('l-js');

  // Entrar: arranca Flutter y quita la landing.
  var arrancada = false;
  function entrar(evento) {
    if (arrancada) return;
    arrancada = true;
    // «Crea tu equipo» abre la inscripción: la app lee ?alta al arrancar.
    if (evento.currentTarget.dataset.entrar === 'alta') history.replaceState(null, '', '?alta');
    var app = document.createElement('script');
    app.src = 'flutter_bootstrap.js';
    document.body.appendChild(app);
    landing.classList.add('saliendo');
    setTimeout(function () { window.scrollTo(0, 0); landing.remove(); }, 400);
  }
  landing.querySelectorAll('[data-entrar]').forEach(function (b) { b.addEventListener('click', entrar); });

  // Enlaces internos sin tocar el hash: con hash, al recargar se abriría la app.
  landing.querySelectorAll('a[href^="#"]').forEach(function (a) {
    a.addEventListener('click', function (e) {
      var destino = document.querySelector(a.getAttribute('href'));
      if (!destino) return;
      e.preventDefault();
      destino.scrollIntoView();
    });
  });

  // El menú marca la sección que se está viendo.
  var enlaces = landing.querySelectorAll('.l-menu a');
  var secciones = Array.prototype.map.call(enlaces, function (a) { return document.querySelector(a.getAttribute('href')); });
  function marcar() {
    var actual = 0;
    secciones.forEach(function (s, i) { if (s && s.getBoundingClientRect().top < 140) actual = i; });
    enlaces.forEach(function (a, i) { a.classList.toggle('activo', i === actual); });
  }
  window.addEventListener('scroll', marcar, { passive: true });

  // Convocatoria del móvil: Voy / No voy cambia el recuento.
  var cuenta = landing.querySelector('[data-cuenta]');
  var botones = landing.querySelectorAll('.l-app-respuesta button');
  botones.forEach(function (b) {
    b.addEventListener('click', function () {
      var r = b.getAttribute('aria-pressed') === 'true' ? '' : b.dataset.respuesta;
      botones.forEach(function (o) { o.setAttribute('aria-pressed', String(o.dataset.respuesta === r)); });
      cuenta.textContent = r === 'voy' ? 8 : 7;
    });
  });

  // La carta del visitante.
  var form = landing.querySelector('.l-formulario');
  var carta = landing.querySelector('.l-carta');
  var nombres = { POR: 'Portero', CIE: 'Cierre', ALA: 'Ala', PIV: 'Pívot' };
  function pintar() {
    var d = form.elements;
    var dorsal = Math.min(99, Math.max(1, parseInt(d.dorsal.value, 10) || 1));
    var nombre = d.nombre.value.trim() || 'Tu nombre';
    carta.querySelector('[data-carta="pos"]').textContent = d.pos.value;
    carta.querySelector('[data-carta="dorsal"]').textContent = dorsal;
    carta.querySelector('[data-carta="nombre"]').textContent = nombre;
    carta.querySelector('[data-carta="puesto"]').textContent = nombres[d.pos.value];
    // Como en la app: quien ha sido MVP pasa a oro y lleva la insignia.
    carta.classList.toggle('oro', d.mvp.checked);
    carta.querySelector('.l-carta-mvp').hidden = !d.mvp.checked;
    carta.setAttribute('aria-label', 'Tu carta: ' + nombre + ', ' + nombres[d.pos.value] + ', dorsal ' + dorsal + (d.mvp.checked ? ', MVP del último partido' : ''));
  }
  form.addEventListener('input', pintar);
  form.addEventListener('change', pintar);
  form.addEventListener('submit', function (e) { e.preventDefault(); });

  // Entradas escalonadas, una vez, al aparecer.
  var grupos = ['.l-seccion .l-titulo', '.l-cabecera-seccion .l-enlace-dorado', '.l-intro', '.l-tarjeta', '.l-linea li',
    '.l-taller', '.l-fotos figure', '.l-explica', '.l-ventajas li', '.l-pregunta', '.l-banda h2', '.l-banda-sub',
    '.l-sello', '.l-fila-fichas b', '.l-marcador + p', '.l-llamada-fila > *'];
  var piezas = landing.querySelectorAll(grupos.join(','));
  var hermanos = new Map();
  piezas.forEach(function (p) {
    var n = hermanos.get(p.parentNode) || 0;
    p.style.setProperty('--orden', Math.min(n, 8));
    hermanos.set(p.parentNode, n + 1);
    p.classList.add('l-entra');
  });
  if (!('IntersectionObserver' in window)) {
    piezas.forEach(function (p) { p.classList.add('visto'); });
    return;
  }
  var vista = new IntersectionObserver(function (entradas) {
    entradas.forEach(function (e) {
      if (e.isIntersecting) { e.target.classList.add('visto'); vista.unobserve(e.target); }
    });
  }, { threshold: 0.12 });
  piezas.forEach(function (p) { vista.observe(p); });
})();
