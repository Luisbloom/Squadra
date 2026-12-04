import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/formulario_acceso.dart';
import 'package:squadra/cuenta/pantalla_mi_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class _Cuenta extends Fake implements ServicioCuenta, ServicioTemporadas {
  ErrorCuenta? fallo;
  final eliminadas = <String>[];

  @override
  Future<String> leerNombre(String id) async => 'Ana';

  @override
  Future<List<Temporada>> listar(String id) async => [];

  @override
  Future<void> eliminarCuenta(String id) async {
    if (fallo case final error?) throw error;
    eliminadas.add(id);
  }
}

class _SinFoto extends Fake implements ServicioFoto {
  @override
  Future<String?> revision(String cuenta) async => null;
}

Future<void> _pulsar(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el alta y el acceso enlazan a los textos legales', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final abiertos = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: FormularioAcceso(
          servicio: _Cuenta(),
          alCambiarClave: () {},
          alCaducar: () {},
          abrirEnlace: (uri) async {
            abiertos.add(uri);
            return true;
          },
        ),
      ),
    );
    // Junto a Google, que también crea cuentas.
    expect(find.textContaining('Si continúas con Google'), findsOneWidget);
    await _pulsar(tester, find.text('Términos de uso'));
    await _pulsar(tester, find.text('Crear una cuenta'));
    await _pulsar(tester, find.text('Política de privacidad').first);
    expect(abiertos, [
      Uri.parse('https://squadra.lmpablos.com/legal/terminos.html'),
      Uri.parse('https://squadra.lmpablos.com/legal/privacidad.html'),
    ]);
  });

  testWidgets('eliminar la cuenta exige escribir ELIMINAR y avisa del error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cuenta = _Cuenta()
      ..fallo = const ErrorCuenta(
        'Pasa el cargo de responsable a otra persona antes de borrar tu cuenta.',
      );
    final abiertos = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: PantallaMiCuenta(
          sesion: const SesionCuenta('ana', 'ana@example.test'),
          servicio: cuenta,
          servicioTemporadas: cuenta,
          servicioFoto: _SinFoto(),
          alCaducar: () => fail('La sesión sigue activa'),
          elegirFoto: (_) async => Uint8List(0),
          abrirEnlace: (uri) async {
            abiertos.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _pulsar(tester, find.text('Cookies'));
    expect(abiertos.single.path, '/legal/cookies.html');

    await _pulsar(tester, find.text('Eliminar mi cuenta'));
    final confirmar = find.widgetWithText(FilledButton, 'Eliminar cuenta');
    expect(tester.widget<FilledButton>(confirmar).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'eliminar');
    await tester.pump();
    expect(tester.widget<FilledButton>(confirmar).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'ELIMINAR');
    await tester.pump();
    await _pulsar(tester, confirmar);
    expect(find.textContaining('Pasa el cargo de responsable'), findsOneWidget);
    expect(cuenta.eliminadas, isEmpty);

    cuenta.fallo = null;
    await _pulsar(tester, find.text('Eliminar mi cuenta'));
    await tester.enterText(find.byType(TextField).last, 'ELIMINAR');
    await tester.pump();
    await _pulsar(tester, confirmar);
    expect(cuenta.eliminadas, ['ana']);
    expect(find.text('Tu cuenta se ha eliminado.'), findsOneWidget);
  });
}
