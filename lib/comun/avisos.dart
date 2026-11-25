import 'package:supabase_flutter/supabase_flutter.dart';

/// Pide al servidor que avise por correo de algo que ya se ha guardado: una
/// invitación, una cuota, un pago por confirmar o el recibo de uno confirmado.
/// El servidor decide a quién y solo si quien lo pide lo hizo. Los correos
/// acompañan: si fallan, lo guardado no cambia, así que el error se ignora.
Future<void> avisarPorCorreo(String tipo, String id, {String? codigo}) async {
  try {
    await Supabase.instance.client.functions.invoke(
      'avisos',
      body: {'tipo': tipo, 'id': id, 'codigo': ?codigo},
    );
  } catch (_) {}
}
