import 'package:supabase_flutter/supabase_flutter.dart';

/// Pide al servidor el aviso de una invitación o de una cuota recién creada.
/// El webhook y el cron gestionan los recibos de Stripe.
/// El servidor decide a quién y solo si quien lo pide lo hizo. Los correos
/// acompañan a la operación ya guardada. El llamador informa por separado de
/// los envíos parciales y de las respuestas inciertas.
Future<void> avisarPorCorreo(String tipo, String id, {String? codigo}) async {
    final respuesta = await Supabase.instance.client.functions.invoke(
      'avisos',
      body: {'tipo': tipo, 'id': id, 'codigo': ?codigo},
    ).timeout(const Duration(seconds: 15));
    final datos = respuesta.data;
    if (datos is! Map || datos['fallidos'] != 0 ||
        datos['enviados'] is! int || (datos['enviados'] as int) < 1) {
      throw StateError('Envío de avisos sin confirmar.');
    }
}
