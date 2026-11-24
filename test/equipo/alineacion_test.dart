import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/equipo/panel_equipo.dart';
import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

/// Plantilla en memoria que aplica los cambios como la función de la base de datos.
class _Equipo extends Fake implements ServicioEquipo {
  _Equipo(this.miembrosIniciales);
  final List<MiembroEquipo> miembrosIniciales;
  late final puestos = {
    for (final m in miembrosIniciales) m.usuarioId: m.puesto,
  };
  final cambios = <(String, String?, String?)>[];
  int completados = 0;

  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      [
        for (final m in miembrosIniciales)
          (
            usuarioId: m.usuarioId,
            nombre: m.nombre,
            cargo: m.cargo,
            posicion: m.posicion,
            dorsal: m.dorsal,
            puesto: puestos[m.usuarioId],
          ),
      ];

  @override
  Future<List<InvitacionEquipo>> invitaciones(
    String cuenta,
    String temporada,
  ) async => const [];

  @override
  Future<void> cambiarAlineacion(
    String cuenta,
    String temporada,
    String jugador,
    String? puesto, {
    String? por,
  }) async {
    cambios.add((jugador, puesto, por));
    if (por != null) puestos[por] = puestos[jugador];
    puestos[jugador] = puesto;
  }

  @override
  Future<int> completarAlineacion(String cuenta, String temporada) async {
    completados++;
    puestos['dani'] = 'cierre';
    return 1;
  }
}

class _SinGastos extends Fake implements ServicioGastos {
  @override
  Future<List<Gasto>> listar(String cuenta, String temporada) async => const [];
  @override
  Future<List<Transferencia>> transferencias(
    String cuenta,
    String temporada,
  ) async => const [];
}

MiembroEquipo _m(String id, String cargo, String? posicion, String? puesto) => (
  usuarioId: id,
  nombre: id[0].toUpperCase() + id.substring(1),
  cargo: cargo,
  posicion: posicion,
  dorsal: null,
  puesto: puesto,
);

final _plantilla = [
  _m('lucia', 'responsable', 'portero', 'portero'),
  _m('ana', 'capitan', 'pivot', 'pivot'),
  _m('marcos', 'jugador', 'ala', 'ala'),
  _m('sergio', 'jugador', 'ala', 'ala'),
  // El cierre está libre; Dani es cierre y está en el banquillo.
  _m('dani', 'jugador', 'cierre', null),
  _m('alex', 'jugador', 'pivot', null),
  _m('javi', 'entrenador', null, null),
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

Future<_Equipo> _montar(
  WidgetTester tester, {
  String cuenta = 'lucia',
  String cargo = 'responsable',
}) async {
  final equipo = _Equipo(_plantilla);
  tester.view.physicalSize = const Size(1250, 2200);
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
          child: _Recargable(
            construir: (recargar) => PanelEquipo(
              usuarioId: cuenta,
              temporada: _temporada(cargo),
              servicio: equipo,
              servicioGastos: _SinGastos(),
              alCaducar: () {},
              alActualizar: recargar,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return equipo;
}

/// Como la ficha: al pedir que se actualice, vuelve a crear el panel.
class _Recargable extends StatefulWidget {
  const _Recargable({required this.construir});
  final Widget Function(VoidCallback recargar) construir;

  @override
  State<_Recargable> createState() => _RecargableState();
}

class _RecargableState extends State<_Recargable> {
  int _version = 0;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(_version),
    child: widget.construir(() => setState(() => _version++)),
  );
}

Finder _carta(String nombre) => find.byWidgetPredicate(
  (w) => w is CartaArrastrable && w.miembro.nombre == nombre,
);

void main() {
  testWidgets('cambia un titular por un suplente desde su carta', (
    tester,
  ) async {
    final equipo = await _montar(tester);
    // Ana es la pívot titular; Álex, pívot, sale primero en los cambios.
    await tester.tap(_carta('Ana'));
    await tester.pumpAndSettle();
    expect(find.text('Titular de PIV'), findsOneWidget);
    expect(find.text('Entra Alex'), findsOneWidget);
    await tester.tap(find.text('Entra Alex'));
    await tester.pumpAndSettle();
    expect(equipo.cambios.single, ('alex', 'pivot', 'ana'));
    expect(find.text('Cambio: entra Alex por Ana.'), findsOneWidget);
    // Ana pasa al banquillo y Alex a la pista.
    final pista = tester.getRect(find.byType(PistaPlantilla));
    expect(pista.contains(tester.getCenter(_carta('Alex'))), isTrue);
    expect(pista.contains(tester.getCenter(_carta('Ana'))), isFalse);
  });

  testWidgets('llena un hueco libre y completa la alineación', (tester) async {
    final equipo = await _montar(tester);
    expect(find.text('Completar alineación'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Puesto libre: CIE'));
    await tester.pumpAndSettle();
    expect(find.text('Puesto de CIE'), findsOneWidget);
    // El cierre del banquillo aparece el primero.
    final opciones = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: opciones.first, matching: find.text('Dani')),
      findsOneWidget,
    );
    await tester.tap(find.text('Dani').last);
    await tester.pumpAndSettle();
    expect(equipo.cambios.single, ('dani', 'cierre', null));
    expect(find.text('Dani juega de CIE.'), findsOneWidget);
    expect(find.text('Completar alineación'), findsNothing);
  });

  testWidgets('arrastrar un suplente sobre un titular hace el cambio', (
    tester,
  ) async {
    final equipo = await _montar(tester);
    final gesto = await tester.startGesture(tester.getCenter(_carta('Alex')));
    await tester.pump();
    await gesto.moveTo(tester.getCenter(_carta('Marcos')));
    await tester.pump();
    await gesto.up();
    await tester.pumpAndSettle();
    expect(equipo.cambios.single, ('alex', 'ala', 'marcos'));
  });

  testWidgets('el entrenador va al cuerpo técnico y no se le puede alinear', (
    tester,
  ) async {
    await _montar(tester);
    await tester.tap(_carta('Javi'));
    await tester.pumpAndSettle();
    expect(find.text('Cuerpo técnico'), findsWidgets);
    expect(find.textContaining('Sacar a la pista'), findsNothing);
    expect(find.textContaining('Entra '), findsNothing);
  });

  testWidgets('un jugador ve la alineación pero no la cambia', (tester) async {
    final equipo = await _montar(tester, cuenta: 'marcos', cargo: 'jugador');
    expect(find.text('Completar alineación'), findsNothing);
    // La carta de otro no abre nada; la suya, solo su ficha.
    await tester.tap(_carta('Ana'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.bySemanticsLabel('Puesto libre: CIE'), findsOneWidget);
    expect(equipo.cambios, isEmpty);
  });

  test('avisa de quien juega fuera de su posición', () {
    expect(
      fueraDePosicion(_m('dani', 'jugador', 'cierre', 'ala')),
      'Juega de ALA',
    );
    expect(fueraDePosicion(_m('ana', 'capitan', 'pivot', 'pivot')), isNull);
    expect(fueraDePosicion(_m('alex', 'jugador', 'pivot', null)), isNull);
  });
}
