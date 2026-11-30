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
    const mensajes = ['a','b'].map(id => ({correo: id+'@example.test', asunto:'Inscripción 20,00 €', texto:'Cuota'}));
    assert.deepEqual(await enviarCorreos(mensajes, 'cuota-test', 'cuota'), {enviados:1, fallidos:1});
    assert.equal(claves.length, 2);
    assert.notEqual(claves[0], claves[1]);
  } finally { globalThis.fetch = anterior; }
});
