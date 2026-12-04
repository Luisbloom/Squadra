import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/formulario_gasto.dart';
import 'package:squadra/gastos/panel_gastos.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

const List<MiembroEquipo> _miembros = [
  (
    usuarioId: 'javi',
    nombre: 'Javi',
    cargo: 'entrenador',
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
  (
    usuarioId: 'dani',
    nombre: 'Dani',
    cargo: 'jugador',
    posicion: null,
    dorsal: null,
    puesto: null,
    eliminado: false,
    fotoRevision: null,
  ),
  (
    usuarioId: 'sergio',
    nombre: 'Sergio',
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

class _Gastos implements ServicioGastos {
  @override
  Future<List<Pago>> pagos(String cuenta, String temporada) async => const [];

  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);

  final filas = <String, Gasto>{};
  final guardados = <Gasto>[];
  Gasto? rectificado;
  @override
  Future<void> rectificar(
    String cuenta,
    String temporada,
    Gasto gasto,
    String operacion,
  ) async {
    rectificado = gasto;
    filas[gasto.id] = gasto;
  }

  Completer<void>? espera;
  @override
  Future<void> guardar(String cuenta, String temporada, Gasto gasto) async {
    guardados.add(gasto);
    await espera?.future;
    filas[gasto.id] = gasto;
  }

  @override
  Future<List<Gasto>> listar(String cuenta, String temporada) async =>
      filas.values.toList();
}

class _Equipo implements ServicioEquipo {
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      _miembros;
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

Future<void> _montar(WidgetTester tester, Widget pantalla) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: TemaSquadra.tema,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: pantalla,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pulsar(WidgetTester tester, Finder objetivo) async {
  await tester.ensureVisible(objetivo);
  await tester.tap(objetivo);
  await tester.pump();
}

Future<void> _escribir(WidgetTester tester, String etiqueta, String valor) =>
    tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == etiqueta,
      ),
      valor,
    );

FormularioGasto _formulario(_Gastos gastos) => FormularioGasto(
  cuenta: 'javi',
  temporada: _temporada('entrenador'),
  miembros: _miembros,
  servicio: gastos,
  alCaducar: () {},
  alCambiarPermiso: () {},
);

void main() {
  testWidgets(
    'el entrenador reparte 10 € entre tres jugadores en orden y no duplica el envío',
    (tester) async {
      final gastos = _Gastos()..espera = Completer<void>();
      await _montar(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: PanelGastos(
              cuenta: 'javi',
              temporada: _temporada('entrenador'),
              servicio: gastos,
              servicioEquipo: _Equipo(),
              alCaducar: () {},
              alActualizarFicha: () {},
              alAbrirTesoreria: () {},
            ),
          ),
        ),
      );
      await _pulsar(tester, find.text('Nuevo gasto'));
      await tester.pumpAndSettle();
      await _pulsar(tester, find.text('Guardar gasto'));
      expect(find.text('Escribe el concepto del gasto.'), findsOneWidget);
      expect(find.text('Escribe un importe como 10,50.'), findsOneWidget);
      expect(find.text('Elige una categoría.'), findsOneWidget);

      await _escribir(tester, 'Concepto', 'Balones nuevos');
      await _escribir(tester, 'Importe', '10');
      await _pulsar(
        tester,
        find.descendant(
          of: find.byType(FormularioGasto),
          matching: find.widgetWithText(ChoiceChip, 'Balones'),
        ),
      );
      await _pulsar(tester, find.text('Sergio'));
      await _pulsar(tester, find.text('Marcos'));
      await _pulsar(tester, find.text('Dani'));
      expect(find.text('1. Sergio'), findsOneWidget);
      expect(find.text('3,34 €'), findsOneWidget);
      expect(find.text('3,33 €'), findsNWidgets(2));
      expect(find.text('Suma 10,00 € de 10,00 €.'), findsOneWidget);

      final boton = find.text('Guardar gasto');
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pump();
      expect(gastos.guardados, hasLength(1));
      final guardado = gastos.guardados.single;
      expect(guardado.partes, [
        (usuarioId: 'sergio', importe: 334),
        (usuarioId: 'marcos', importe: 333),
        (usuarioId: 'dani', importe: 333),
      ]);
      expect(guardado.personalizado, isFalse);
      expect(guardado.pagadorId, 'javi');
      gastos.espera!.complete();
      await tester.pumpAndSettle();
      await _pulsar(tester, find.widgetWithText(ListTile, 'Balones nuevos'));
      await tester.pumpAndSettle();
      for (final (jugador, importe) in [
        ('1. Sergio', '3,34 €'),
        ('2. Marcos', '3,33 €'),
        ('3. Dani', '3,33 €'),
      ]) {
        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, jugador),
            matching: find.text(importe),
          ),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'un reparto personalizado de 19,99 € sobre 20 € no se envía hasta cuadrar',
    (tester) async {
      final gastos = _Gastos();
      await _montar(tester, _formulario(gastos));
      await _escribir(tester, 'Concepto', 'Inscripción');
      await _escribir(tester, 'Importe', '20');
      await _pulsar(tester, find.widgetWithText(ChoiceChip, 'Inscripción'));
      await _pulsar(tester, find.text('Personalizado'));
      await _pulsar(tester, find.text('Marcos'));
      await _pulsar(tester, find.text('Dani'));
      final campos = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == '0,00',
      );
      // El primero es el importe total; después, uno por participante.
      await tester.enterText(campos.at(1), '10');
      await tester.enterText(campos.at(2), '9,99');
      await tester.pump();
      await _pulsar(tester, find.text('Guardar gasto'));
      expect(gastos.guardados, isEmpty);
      expect(
        find.textContaining(
          'El reparto suma 19,99 € y el gasto es de 20,00 €.',
        ),
        findsOneWidget,
      );
      await tester.enterText(campos.at(2), '10');
      await tester.pump();
      await _pulsar(tester, find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(gastos.guardados.single.personalizado, isTrue);
      expect(gastos.guardados.single.partes.map((p) => p.importe), [
        1000,
        1000,
      ]);
    },
  );

  testWidgets(
    'la lista filtra por categoría y pagador, muestra el detalle y respeta los permisos',
    (tester) async {
      final gastos = _Gastos();
      for (final g in [
        Gasto(
          id: 'pista',
          autorId: 'javi',
          pagadorId: 'javi',
          concepto: 'Alquiler de pista',
          importe: 12000,
          fecha: DateTime(2026, 11, 2),
          categoria: CategoriaGasto.alquilerPista,
          personalizado: false,
          partes: const [
            (usuarioId: 'javi', importe: 6000),
            (usuarioId: 'marcos', importe: 6000),
          ],
        ),
        Gasto(
          id: 'taxi',
          autorId: 'javi',
          pagadorId: 'dani',
          concepto: 'Taxi a Getafe',
          importe: 2400,
          fecha: DateTime(2026, 11, 28),
          categoria: CategoriaGasto.transporte,
          personalizado: true,
          partes: const [
            (usuarioId: 'dani', importe: 1400),
            (usuarioId: 'marcos', importe: 1000),
          ],
        ),
      ]) {
        gastos.filas[g.id] = g;
      }
      var abreTesoreria = false;
      Widget panel(String cargo, String cuenta) => Scaffold(
        body: SingleChildScrollView(
          child: PanelGastos(
            key: ValueKey(cargo),
            cuenta: cuenta,
            temporada: _temporada(cargo),
            servicio: gastos,
            servicioEquipo: _Equipo(),
            alCaducar: () {},
            alActualizarFicha: () {},
            alAbrirTesoreria: () => abreTesoreria = true,
          ),
        ),
      );
      await _montar(tester, panel('jugador', 'marcos'));
      expect(find.text('144,00 €'), findsOneWidget);
      expect(find.text('Nuevo gasto'), findsNothing);
      await _pulsar(tester, find.widgetWithText(ChoiceChip, 'Transporte'));
      expect(find.widgetWithText(ListTile, 'Alquiler de pista'), findsNothing);
      expect(find.text('Taxi a Getafe'), findsOneWidget);
      await _pulsar(tester, find.widgetWithText(ChoiceChip, 'Todas'));
      await _pulsar(tester, find.text('Pagó cualquiera'));
      await tester.pumpAndSettle();
      await _pulsar(tester, find.text('Pagó Javi').last);
      await tester.pumpAndSettle();
      expect(find.text('Taxi a Getafe'), findsNothing);
      expect(
        find.widgetWithText(ListTile, 'Alquiler de pista'),
        findsOneWidget,
      );

      await _pulsar(tester, find.widgetWithText(ListTile, 'Alquiler de pista'));
      await tester.pumpAndSettle();
      expect(find.text('1. Javi'), findsOneWidget);
      expect(find.text('2. Marcos'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
      expect(find.text('Rectificar gasto'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await _montar(tester, panel('responsable', 'javi'));
      expect(find.text('Nuevo gasto'), findsOneWidget);
      await _pulsar(tester, find.text('Ver cobros y caja en Tesorería'));
      expect(abreTesoreria, isTrue);
      await _pulsar(tester, find.widgetWithText(ListTile, 'Taxi a Getafe'));
      await tester.pumpAndSettle();
      expect(find.text('Reparto personalizado'), findsOneWidget);
      expect(find.text('14,00 €'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
      expect(find.text('Eliminar'), findsNothing);
      await _pulsar(tester, find.text('Rectificar gasto'));
      await tester.pumpAndSettle();
      await _escribir(tester, 'Concepto', 'Taxi corregido');
      await _pulsar(tester, find.text('Guardar rectificación'));
      await tester.pumpAndSettle();
      expect(gastos.rectificado!.concepto, 'Taxi corregido');
      expect(gastos.rectificado!.personalizado, isTrue);
      expect(find.widgetWithText(ListTile, 'Taxi corregido'), findsOneWidget);
    },
  );
}
