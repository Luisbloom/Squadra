import test from 'node:test';
import assert from 'node:assert/strict';
globalThis.Deno = { env: { get: name => name === 'RESEND_API_KEY' ? 'prueba' : undefined } };
const { enviarCorreos } = await import('../../supabase/functions/_compartido/servidor.ts');

test('un fallo de red permite enviar el segundo correo con asunto en euros', async () => {
  const claves = [];
  const anterior = globalThis.fetch;
  globalThis.fetch = async (_, opciones) => {
    claves.push(new Headers(opciones.headers).get('Idempotency-Key'));
    if (claves.length === 1) throw Error('fallo simulado');
    return new Response(null, {status: 200});
  };
  try {
    const mensajes = ['a','b'].map(id => ({correo: id+'@example.com', asunto:'Inscripción 20,00 €', texto:'Cuota'}));
    assert.deepEqual(await enviarCorreos(mensajes, 'cuota-test', 'cuota'), {enviados:1, fallidos:1});
    assert.equal(claves.length, 2);
    assert.notEqual(claves[0], claves[1]);
  } finally { globalThis.fetch = anterior; }
});

test('no se envía a dominios reservados de las cuentas de prueba', async () => {
  let llamadas = 0;
  const anterior = globalThis.fetch;
  globalThis.fetch = async () => { llamadas++; return new Response(null, {status: 200}); };
  try {
    const mensajes = ['marcos@squadra.test', 'x@demo.example', 'real@example.com']
      .map(correo => ({correo, asunto: 'Aviso', texto: 'Cuota'}));
    assert.deepEqual(await enviarCorreos(mensajes, 'cuota-reservados', 'cuota'), {enviados: 1, fallidos: 2});
    assert.equal(llamadas, 1);
  } finally { globalThis.fetch = anterior; }
});
