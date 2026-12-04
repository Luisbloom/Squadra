import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/documentos/documento.dart';
import 'package:squadra/documentos/panel_documentos.dart';
import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

const List<MiembroEquipo> _miembros = [
  (
    usuarioId: 'lucia',
    nombre: 'Lucía',
    cargo: 'responsable',
    posicion: null,
    dorsal: null,
    puesto: null,
    eliminado: false,
    fotoRevision: null,
  ),
  (
    usuarioId: 'ana',
    nombre: 'Ana',
    cargo: 'capitan',
    posicion: null,
    dorsal: null,
    puesto: null,
    eliminado: false,
    fotoRevision: null,
  ),
  (
    usuarioId: 'marcos',
    nombre: 'Marcos',
    cargo: 'jugador',
    posicion: null,
    dorsal: null,
    puesto: null,
    eliminado: false,
    fotoRevision: null,
  ),
];

Temporada _temporada(String cargo) => Temporada(
  id: 'liga',
  cargo: cargo,
  archivada: false,
  datos: DatosTemporada(
    nombre: 'Liga de invierno',
    equipo: 'Squadra FS',
    sede: 'Pabellón Norte',
    inicio: DateTime(2026, 9, 1),
    fin: DateTime(2027, 6, 30),
  ),
);

Documento _documento(String id, String titulo, {String autor = 'lucia'}) =>
    Documento(
      id: id,
      autorId: autor,
      titulo: titulo,
      categoria: CategoriaDocumento.reglamento,
      ruta: 'liga/$id.pdf',
      tipoMime: 'application/pdf',
      tamano: 240 * 1024,
      subidoEl: DateTime(2026, 11, 2),
    );

class _Documentos implements ServicioDocumentos {
  final filas = <Documento>[];
  final subidas = <String>[];
  final eliminados = <String>[];
  Completer<void>? espera;
  Object? fallo;

  @override
  Future<List<Documento>> listar(String cuenta, String temporada) async => [
    ...filas,
  ];

  @override
  Future<void> subir(
    String cuenta,
    String temporada, {
    required String id,
    required String titulo,
    required CategoriaDocumento categoria,
    required ArchivoElegido archivo,
    required void Function(double) alAvanzar,
  }) async {
    subidas.add(id);
    alAvanzar(.5);
    await espera?.future;
    if (fallo case final error?) {
      fallo = null;
      throw error;
    }
    filas.add(
      Documento(
        id: id,
        autorId: cuenta,
        titulo: titulo,
        categoria: categoria,
        ruta: '$temporada/$id.pdf',
        tipoMime: tipoDocumento(archivo),
        tamano: archivo.bytes.length,
        subidoEl: DateTime(2026, 11, 24),
      ),
    );
  }

  @override
  Future<void> editar(
    String cuenta,
    String temporada,
    String id,
    String titulo,
    CategoriaDocumento categoria,
  ) async {}

  @override
  Future<Uri> enlace(String cuenta, Documento documento) async =>
      Uri.parse('https://firmado.test/${documento.ruta}');

  @override
  Future<void> eliminar(String cuenta, String temporada, String id) async {
    eliminados.add(id);
    filas.removeWhere((d) => d.id == id);
  }
}

class _Equipo implements ServicioEquipo {
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      _miembros;
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

ArchivoElegido _archivo(String nombre, int bytes) =>
    (nombre: nombre, bytes: Uint8List(bytes));

Future<void> _montar(
  WidgetTester tester,
  _Documentos servicio, {
  String cuenta = 'ana',
  String cargo = 'capitan',
  ArchivoElegido? archivo,
  List<Uri>? abiertos,
}) async {
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: TemaSquadra.tema,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PanelDocumentos(
            cuenta: cuenta,
            temporada: _temporada(cargo),
            servicio: servicio,
            servicioEquipo: _Equipo(),
            alCaducar: () {},
            alActualizarFicha: () {},
            elegirArchivo: () async => archivo,
            abrirEnlace: (uri) async {
              abiertos?.add(uri);
              return true;
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _subir(WidgetTester tester) async {
  await tester.tap(find.text('Subir documento'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Subir'));
  await tester.pump();
}

void main() {
  test('valida formato y tamaño como el bucket', () {
    expect(tipoDocumento(_archivo('acta.PDF', 10)), 'application/pdf');
    expect(tipoDocumento(_archivo('foto.jpeg', 10)), 'image/jpeg');
    expect(
      tipoDocumento(_archivo('limite.png', tamanoMaximoDocumento)),
      'image/png',
    );
    for (final malo in [
      _archivo('notas.docx', 10),
      _archivo('sin_extension', 10),
      _archivo('vacio.pdf', 0),
      _archivo('grande.pdf', tamanoMaximoDocumento + 1),
    ]) {
      expect(() => tipoDocumento(malo), throwsA(isA<ErrorCuenta>()));
    }
    expect(
      tituloDeArchivo('reserva_pista-noviembre.pdf'),
      'reserva pista noviembre',
    );
    expect(tamanoLegible(240 * 1024), '240 KB');
    expect(tamanoLegible(1258291), '1,2 MB');
  });

  testWidgets('la capitana sube un PDF viendo el progreso', (tester) async {
    final servicio = _Documentos()..espera = Completer<void>();
    await _montar(
      tester,
      servicio,
      archivo: _archivo('Reserva_pista_noviembre.pdf', 2048),
    );
    expect(find.textContaining('Aún no hay documentos'), findsOneWidget);
    await tester.tap(find.text('Subir documento'));
    await tester.pumpAndSettle();
    expect(find.text('Reserva pista noviembre'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Subir'));
    await tester.pump();

    expect(find.text('50 %'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    servicio.espera!.complete();
    await tester.pumpAndSettle();

    expect(find.text('50 %'), findsNothing);
    expect(
      find.text('Documento «Reserva pista noviembre» guardado.'),
      findsOneWidget,
    );
    expect(find.textContaining('Ana · 24 nov 2026 · 2 KB'), findsOneWidget);
    expect(servicio.subidas, hasLength(1));
  });

  testWidgets(
    'si la subida falla no aparece una funda rota y se reintenta con el mismo id',
    (tester) async {
      final servicio = _Documentos()
        ..fallo = const ErrorCuenta(
          'Sin conexión durante la subida. Reintenta.',
        );
      await _montar(tester, servicio, archivo: _archivo('recibo.jpg', 900));
      await _subir(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('Sin conexión durante la subida. Reintenta.'),
        findsOneWidget,
      );
      expect(servicio.filas, isEmpty);
      expect(find.text('Sin subir'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(servicio.subidas, hasLength(2));
      expect(servicio.subidas.toSet(), hasLength(1));
      expect(servicio.filas.single.titulo, 'recibo');
      expect(find.text('Sin subir'), findsNothing);
    },
  );

  testWidgets('descartar una subida fallida retira su reserva', (tester) async {
    final servicio = _Documentos()
      ..fallo = const ErrorCuenta('Falta subir el archivo.');
    await _montar(tester, servicio, archivo: _archivo('acta.pdf', 10));
    await _subir(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(servicio.eliminados, servicio.subidas);
    expect(find.text('Sin subir'), findsNothing);
  });

  testWidgets('rechaza un archivo de más de 10 MB sin intentar subirlo', (
    tester,
  ) async {
    final servicio = _Documentos();
    await _montar(
      tester,
      servicio,
      archivo: _archivo('video.png', tamanoMaximoDocumento + 1),
    );
    await tester.tap(find.text('Subir documento'));
    await tester.pumpAndSettle();
    expect(find.text('El archivo supera los 10 MB.'), findsOneWidget);
    expect(find.text('Datos del documento'), findsNothing);
    expect(servicio.subidas, isEmpty);
  });

  testWidgets('el jugador abre un documento pero no puede subir ni borrar', (
    tester,
  ) async {
    final servicio = _Documentos()..filas.add(_documento('r1', 'Reglamento'));
    final abiertos = <Uri>[];
    await _montar(
      tester,
      servicio,
      cuenta: 'marcos',
      cargo: 'jugador',
      abiertos: abiertos,
    );
    expect(find.text('Subir documento'), findsNothing);
    await tester.tap(find.text('Reglamento'));
    await tester.pumpAndSettle();
    expect(find.text('Subido por Lucía el 2 nov 2026'), findsOneWidget);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(abiertos, [Uri.parse('https://firmado.test/liga/r1.pdf')]);
  });

  testWidgets(
    'el editor no toca lo ajeno y la responsable borra tras confirmar',
    (tester) async {
      final servicio = _Documentos()..filas.add(_documento('r1', 'Reglamento'));
      await _montar(tester, servicio);
      await tester.tap(find.text('Reglamento'));
      await tester.pumpAndSettle();
      expect(find.text('Eliminar'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await _montar(tester, servicio, cuenta: 'lucia', cargo: 'responsable');
      await tester.tap(find.text('Reglamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(servicio.eliminados, isEmpty);

      await tester.tap(find.text('Reglamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(servicio.eliminados, ['r1']);
      expect(find.text('Documento eliminado.'), findsOneWidget);
      expect(find.text('Reglamento'), findsNothing);
    },
  );
}
