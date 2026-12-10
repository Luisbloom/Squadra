import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/cuenta/interruptor_verificacion.dart';
import 'package:squadra/tema/tema_squadra.dart';

class _Verificacion extends Fake implements ServicioAdmin {
  EstadoVerificacion estado = const SinVerificacion();

  @override
  Future<EstadoVerificacion> estadoVerificacion() async => estado;

  @override
  Future<AltaVerificacion> altaVerificacion() async => (
    factor: 'f1',
    enlace: 'otpauth://totp/Squadra:ana?secret=ABC&issuer=Squadra',
    clave: 'ABC',
  );

  @override
  Future<void> verificar(String factor, String codigo) async {
    if (codigo != '123456') throw const ErrorAdmin('Código incorrecto.');
    estado = const Verificada();
  }

  @override
  Future<void> desactivarVerificacion() async =>
      estado = const SinVerificacion();

  bool correo = false;

  @override
  Future<bool> correoActivo() async => correo;

  @override
  Future<void> usarCorreo(bool activar) async => correo = activar;
}

void main() {
  testWidgets('cualquier usuario activa y quita la verificación en dos pasos', (
    tester,
  ) async {
    final servicio = _Verificacion();
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        locale: const Locale('es', 'ES'),
        supportedLocales: const [Locale('es', 'ES')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: InterruptorVerificacion(servicio: servicio)),
      ),
    );
    await tester.pumpAndSettle();
    bool activa() =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value;
    expect(activa(), isFalse);

    // Activar: QR y código.
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Protege tu cuenta'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Código QR para la app de verificación'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '000000');
    await tester.pumpAndSettle();
    expect(find.text('Código incorrecto.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(activa(), isTrue);
    expect(find.text('Verificación en dos pasos activada.'), findsOneWidget);

    // Quitar: pide confirmación y Cancelar no cambia nada.
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(activa(), isTrue);
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(activa(), isFalse);
    expect(servicio.estado, isA<SinVerificacion>());

    // Código por correo: se activa directo y se quita con confirmación.
    final correo = find.byType(SwitchListTile).last;
    expect(find.text('Código por correo'), findsOneWidget);
    await tester.tap(correo);
    await tester.pumpAndSettle();
    expect(servicio.correo, isTrue);
    expect(find.text('Código por correo activado.'), findsOneWidget);
    await tester.tap(correo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(servicio.correo, isFalse);
  });
}
