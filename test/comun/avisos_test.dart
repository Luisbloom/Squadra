import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/comun/avisos.dart';

void main() {
  test('una cuota cobrada solo a quien la crea no es un fallo de envío', () {
    expect(avisoConfirmado('cuota', {'enviados': 0, 'fallidos': 0}), isTrue);
    expect(avisoConfirmado('cuota', {'enviados': 3, 'fallidos': 0}), isTrue);
  });

  test('una invitación sin envío, o cualquier fallo, sigue sin confirmar', () {
    expect(
      avisoConfirmado('invitacion', {'enviados': 0, 'fallidos': 0}),
      isFalse,
    );
    expect(avisoConfirmado('cuota', {'enviados': 2, 'fallidos': 1}), isFalse);
    expect(avisoConfirmado('cuota', {'error': 'x'}), isFalse);
    expect(avisoConfirmado('cuota', null), isFalse);
  });
}
