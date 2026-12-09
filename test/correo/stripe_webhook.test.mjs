import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import test from 'node:test';

let atender;
const entorno = {
  SUPABASE_URL: 'https://squadra.example.test',
  SUPABASE_SERVICE_ROLE_KEY: 'prueba',
  RESEND_API_KEY: 'prueba',
  STRIPE_WEBHOOK_SECRET: 'firma-local',
};
globalThis.Deno = {
  env: { get: nombre => entorno[nombre] },
  serve: handler => { atender = handler; },
};
await import('../../supabase/functions/stripe-webhook/index.ts');
const { enviarRecibos } = await import('../../supabase/functions/_compartido/recibos.ts');

function evento(tipo, estado = 'paid', moneda = 'eur') {
  const cuerpo = JSON.stringify({
    type: tipo,
    data: { object: { id: 'cs_test_local', metadata: { pago: 'pago-local' },
      amount_total: 2000, currency: moneda, payment_status: estado } },
  });
  const fecha = Math.floor(Date.now() / 1000);
  const firma = createHmac('sha256', entorno.STRIPE_WEBHOOK_SECRET)
    .update(`${fecha}.${cuerpo}`).digest('hex');
  return new Request('https://ejemplo.test/webhook', { method: 'POST', body: cuerpo,
    headers: { 'Stripe-Signature': `t=${fecha},v1=${firma}` } });
}

test('volver de Checkout o declarar un pago sin firma deja la cuota intacta', async t => {
  const llamadas = t.mock.method(globalThis, 'fetch', () => {
    throw Error('Estas peticiones no deben tocar la tesorería');
  });
  const url = 'https://ejemplo.test/webhook';
  const regreso = await atender(new Request(url));
  assert.equal(regreso.status, 200);
  assert.match(await regreso.text(), /consultar el estado/);
  const aviso = evento('checkout.session.completed');
  aviso.headers.delete('Stripe-Signature');
  assert.equal((await atender(aviso)).status, 400);
  assert.equal(llamadas.mock.callCount(), 0);
});

test('la repetición y el cron recuperan el recibo sin duplicar el abono ni el correo', async t => {
  const claves = [];
  const adjuntos = [];
  const resultados = [];
  let confirmado = false;
  let autorizado = false;
  let enviado = false;
  let abonos = 0;
  t.mock.method(globalThis, 'fetch', async (url, opciones) => {
    const cuerpo = JSON.parse(opciones.body);
    const respuesta = dato => Response.json(dato);
    switch (new URL(url).pathname) {
      case '/rest/v1/rpc/confirmar_pago_tarjeta': {
        assert.equal(cuerpo.p_importe_centimos, 2000);
        const nuevo = !confirmado;
        if (nuevo) { confirmado = true; abonos++; }
        return respuesta(nuevo);
      }
      case '/rest/v1/rpc/reservar_recibos_tarjeta':
        return respuesta(confirmado && autorizado && !enviado ? [{
          correo: 'equipo@example.test', asunto: 'Pago confirmado: 20,00 €',
          texto: 'Recibo del pago', pago: 'pago-local', reserva: 'reserva-local',
        }] : []);
      case '/rest/v1/rpc/datos_recibo':
        assert.equal(cuerpo.p_pago, 'pago-local');
        return respuesta([{ numero: 'R-20261209-PAGOLOCA', fecha: '2026-12-09T17:30:00Z',
          importe_centimos: 2000, concepto: 'Inscripción', equipo: 'Sala Sur',
          temporada: 'Liga 2026-27', pagador: 'Marcos', metodo: 'tarjeta' }]);
      case '/emails':
        claves.push(new Headers(opciones.headers).get('Idempotency-Key'));
        adjuntos.push(cuerpo.attachments);
        return new Response(null, {status: claves.length === 1 ? 429 : 200});
      case '/rest/v1/rpc/finalizar_recibo_tarjeta':
        resultados.push(cuerpo.p_estado);
        enviado = cuerpo.p_estado === 'aceptado';
        autorizado = false;
        return respuesta(null);
      default: throw Error('Llamada inesperada: ' + url);
    }
  });
  autorizado = true;
  assert.equal((await atender(evento('checkout.session.completed'))).status, 200);
  // El proveedor rechaza el primer envío. Un aviso duplicado durante la
  // espera no debe volver a enviarlo; el cron lo recupera tras la espera.
  assert.equal((await atender(evento('checkout.session.completed'))).status, 200);
  autorizado = true;
  assert.deepEqual(await enviarRecibos(), {enviados: 1, fallidos: 0});
  assert.equal((await atender(evento('checkout.session.completed'))).status, 200);
  assert.equal(abonos, 1);
  assert.deepEqual(resultados, ['rechazado', 'aceptado']);
  assert.equal(claves.length, 2);
  assert.equal(claves[0], claves[1]);
  // El recibo en PDF va adjunto, idéntico en el reintento (misma clave).
  assert.equal(adjuntos[0][0].filename, 'recibo-R-20261209-PAGOLOCA.pdf');
  assert.match(Buffer.from(adjuntos[0][0].content, 'base64').toString('latin1'), /^%PDF-1\.4/);
  assert.deepEqual(adjuntos[0], adjuntos[1]);
});

test('una sesión caducada libera la reserva y una pendiente de pago espera confirmación', async t => {
  const llamadas = [];
  t.mock.method(globalThis, 'fetch', async (url, opciones) => {
    llamadas.push([new URL(url).pathname, JSON.parse(opciones.body)]);
    return Response.json(null);
  });
  assert.equal((await atender(evento('checkout.session.completed', 'unpaid'))).status, 200);
  assert.equal((await atender(evento('checkout.session.completed', 'paid', 'usd'))).status, 400);
  assert.deepEqual(llamadas, []);
  assert.equal((await atender(evento('checkout.session.expired', 'unpaid'))).status, 200);
  assert.deepEqual(llamadas, [['/rest/v1/rpc/cancelar_pago_tarjeta',
    {p_pago:'pago-local', p_sesion:'cs_test_local'}]]);
});
