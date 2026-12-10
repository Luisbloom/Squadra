import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/admin/panel_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';

class _Admin implements ServicioAdmin {
  final archivadas = <(String, bool)>[];
  final traspasos = <(String, String)>[];

  @override
  Future<bool> soySuperadmin() async => true;

  @override
  Future<Map<String, dynamic>> estadisticas() async => {
    'usuarios': 7,
    'activos_30d': 3,
    'temporadas_activas': 2,
    'temporadas_archivadas': 1,
    'actividades': 12,
    'partidos_jugados': 4,
    'documentos': 5,
    'cobrado_tarjeta': 4500,
    'gastos': 12000,
    'altas_por_mes': [
      for (var m = 1; m <= 12; m++)
        {'mes': '2026-${m.toString().padLeft(2, '0')}-01', 'valor': m % 3},
    ],
    'cobros_por_mes': [
      for (var m = 1; m <= 12; m++)
        {'mes': '2026-${m.toString().padLeft(2, '0')}-01', 'valor': 0},
    ],
    'actividades_por_mes': [
      for (var m = 1; m <= 12; m++)
        {'mes': '2026-${m.toString().padLeft(2, '0')}-01', 'valor': m},
    ],
    'cargos': {'responsable': 2, 'jugador': 5},
    'metodos': {'tarjeta': 4500},
  };

  @override
  Future<List<TemporadaAdmin>> temporadas() async => [
    (
      id: 't1',
      nombre: 'Liga',
      equipo: 'Leones',
      archivada: false,
      responsable: 'Ana',
      miembros: 2,
    ),
  ];

  @override
  Future<List<UsuarioAdmin>> usuarios() async => [
    (
      id: 'u1',
      nombre: 'Ana',
      correo: 'ana@example.com',
      alta: DateTime.utc(2026, 11, 1),
      ultimoAcceso: null,
      temporadas: 1,
      superadmin: true,
    ),
  ];

  @override
  Future<List<MiembroAdmin>> miembros(String temporada) async => [
    (id: 'u1', nombre: 'Ana', cargo: 'responsable'),
    (id: 'u2', nombre: 'Luis', cargo: 'jugador'),
  ];

  @override
  Future<void> archivar(String temporada, bool archivar) async =>
      archivadas.add((temporada, archivar));

  @override
  Future<void> cambiarResponsable(String temporada, String usuario) async =>
      traspasos.add((temporada, usuario));
}

void main() {
  testWidgets(
    'el panel enseña las cifras y archiva y traspasa con confirmación',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      addTearDown(tester.view.reset);
      final admin = _Admin();
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: PanelAdmin(servicio: admin),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('usuarios'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('Altas de usuarios'), findsOneWidget);
      expect(find.text('Miembros por cargo'), findsOneWidget);
      expect(find.text('Jugador'), findsOneWidget);
      expect(find.textContaining('ana@example.com'), findsOneWidget);
      expect(find.text('Super admin'), findsOneWidget);

      Future<void> pulsar(Finder boton) async {
        await tester.ensureVisible(boton.first);
        await tester.tap(boton.first);
        await tester.pumpAndSettle();
      }

      await pulsar(find.byTooltip('Acciones de Liga'));
      await pulsar(find.text('Archivar'));
      await pulsar(find.text('Confirmar'));
      expect(admin.archivadas, [('t1', true)]);

      await pulsar(find.byTooltip('Acciones de Liga'));
      await pulsar(find.text('Cambiar responsable'));
      expect(find.text('Ana · responsable'), findsNothing);
      await pulsar(find.text('Luis · jugador'));
      await pulsar(find.text('Confirmar'));
      expect(admin.traspasos, [('t1', 'u2')]);
      expect(find.text('Responsable cambiado.'), findsOneWidget);
    },
  );
}
