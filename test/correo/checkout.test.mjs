import assert from 'node:assert/strict';
import test from 'node:test';

let atender;
const entorno = {
  SUPABASE_URL: 'https://squadra.example.test',
  SUPABASE_SERVICE_ROLE_KEY: 'servicio-local',
  STRIPE_SECRET_KEY: 'sk_test_local',
};
globalThis.Deno = {
  env: { get: nombre => entorno[nombre] },
  serve: handler => { atender = handler; },
};
const { vuelta } = await import('../../supabase/functions/pagar-con-tarjeta/index.ts');

function solicitud(pago, importe, vuelta) {
  return new Request('https://squadra.example.test/pagar', {
    method: 'POST',
    headers: { Authorization: 'Bearer jugador' },
    body: JSON.stringify({ pago, temporada: 'equipo', cuota: 'pista', importe_esperado: importe, vuelta }),
  });
}

test('dos solicitudes de una cuota generan la misma operación de Stripe por la cifra aceptada', async t => {
  const intentos = [];
  const asociaciones = [];
  const checkout = { expira_el: new Date(Date.now() + 3600000).toISOString(),
    vuelta: 'https://equipo.example.test/agenda', concepto: 'Pista', correo: 'ana@example.test' };
  t.mock.method(globalThis, 'fetch', async (url, opciones) => {
    const ruta = new URL(url).pathname;
    if (ruta === '/auth/v1/user') return Response.json({ id: 'ana', email: checkout.correo });
    if (ruta === '/v1/checkout/sessions') {
      intentos.push({ clave: new Headers(opciones.headers).get('Idempotency-Key'), datos: opciones.body.toString() });
      return Response.json({ id: 'cs_test_1', url: 'https://checkout.example.test/1' });
    }
    const args = JSON.parse(opciones.body);
    switch (ruta) {
      case '/rest/v1/rpc/iniciar_pago_tarjeta':
        if (args.p_importe_esperado !== 1000) return Response.json({message: 'Ha cambiado la cuota.'}, {status: 400});
        return Response.json([{ pago_id: 'reserva-compartida', importe_centimos: 1000, sesion: null }]);
      case '/rest/v1/rpc/preparar_checkout':
        return Response.json([checkout]);
      case '/rest/v1/rpc/asociar_sesion_stripe':
        asociaciones.push(args);
        return Response.json(null);
      default: throw Error('Ruta inesperada: ' + ruta);
    }
  });
  assert.equal((await atender(solicitud('obsoleto', 999, checkout.vuelta))).status, 400);
  assert.equal(intentos.length, 0);
  const respuestas = await Promise.all([
    atender(solicitud('peticion-1', 1000, checkout.vuelta)),
    atender(solicitud('peticion-2', 1000, 'https://equipo.example.test/tesoreria')),
  ]);
  assert.deepEqual(respuestas.map(r => r.status), [200, 200]);
  assert.equal(intentos.length, 2);
  assert.deepEqual(intentos[0], intentos[1]);
  assert.equal(intentos[0].clave, 'squadra-checkout-reserva-compartida');
  const datos = new URLSearchParams(intentos[0].datos);
  assert.equal(datos.get('line_items[0][price_data][unit_amount]'), '1000');
  assert.equal(datos.get('line_items[0][quantity]'), '1');
  assert.equal(datos.get('success_url'), checkout.vuelta);
  assert.deepEqual(asociaciones, Array(2).fill({p_pago: 'reserva-compartida', p_sesion: 'cs_test_1'}));
});

test('la vuelta de Stripe solo lleva a la web de Squadra o a localhost', () => {
  const movil = 'https://squadra.example.test/functions/v1/stripe-webhook';
  assert.equal(vuelta('https://squadra.lmpablos.com/#/temporada'), 'https://squadra.lmpablos.com');
  assert.equal(vuelta('http://localhost:5173'), 'http://localhost:5173');
  assert.equal(vuelta('http://127.0.0.1:8080/x'), 'http://127.0.0.1:8080');
  for (const ajena of ['https://evil.example', 'https://squadra.lmpablos.com.evil.example',
    'http://squadra.lmpablos.com', 'javascript:alert(1)', 'no es url', null, 42]) {
    assert.equal(vuelta(ajena), movil, String(ajena));
  }
});
