import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/avisos_push.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';

class _Avisos implements ServicioAvisos {
  _Avisos({this.disponible = true});

  @override
  final bool disponible;
  @override
  bool bloqueados = false;
  bool activo = false;
  Object? errorActivar;
  final llamadas = <String>[];

  @override
  Future<bool> activos(String cuenta) async => activo;

  @override
  Future<void> activar(String cuenta) async {
    llamadas.add('activar $cuenta');
    if (errorActivar case final error?) throw error;
    activo = true;
  }

  @override
  Future<void> desactivar(String cuenta) async {
    llamadas.add('desactivar $cuenta');
    activo = false;
  }
}

Future<void> _montar(WidgetTester tester, ServicioAvisos servicio) =>
    tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: Scaffold(
          body: InterruptorAvisos(
            cuenta: 'ana',
            servicio: servicio,
            alCaducar: () => fail('La sesión sigue activa'),
          ),
        ),
      ),
    );

void main() {
  testWidgets('activa y desactiva los avisos, y explica un fallo', (
    tester,
  ) async {
    final avisos = _Avisos()
      ..errorActivar = const ErrorCuenta(
        'Los avisos aún no están configurados.',
      );
    await _montar(tester, avisos);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await tester.tap(find.text('Avisos en este dispositivo'));
    await tester.pumpAndSettle();
    expect(find.text('Los avisos aún no están configurados.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    avisos.errorActivar = null;
    await tester.tap(find.text('Avisos en este dispositivo'));
    await tester.pumpAndSettle();
    expect(find.text('Avisos activados en este dispositivo.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('Avisos en este dispositivo'));
    await tester.pumpAndSettle();
    expect(avisos.llamadas, ['activar ana', 'activar ana', 'desactivar ana']);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('avisa si el navegador bloquea las notificaciones', (
    tester,
  ) async {
    await _montar(tester, _Avisos()..bloqueados = true);
    await tester.pumpAndSettle();
    expect(find.textContaining('están bloqueadas'), findsOneWidget);
  });

  testWidgets('no aparece donde no hay avisos', (tester) async {
    await _montar(tester, _Avisos(disponible: false));
    expect(find.byType(SwitchListTile), findsNothing);
  });
}
