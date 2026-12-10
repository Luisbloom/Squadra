import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/admin/panel_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';

List<Map<String, Object>> _serie(int Function(int) valor) => [
  for (var m = 1; m <= 12; m++)
    {'mes': '2026-${m.toString().padLeft(2, '0')}-01', 'valor': valor(m)},
];

class _Admin implements ServicioAdmin {
  final archivadas = <(String, bool)>[];
  final traspasos = <(String, String)>[];
  final bloqueos = <(String, bool)>[];

  @override
  Future<bool> soySuperadmin() async => true;

  @override
  Future<Map<String, dynamic>> estadisticas() async => {
    'usuarios': 7,
    'activos_30d': 3,
    'temporadas_activas': 2,
    'temporadas_archivadas': 1,
    'miembros': 9,
    'actividades': 12,
    'partidos_jugados': 4,
    'documentos': 5,
    'cobrado_tarjeta': 4500,
    'cobrado': 6000,
    'gastos': 12000,
    'mes': {'altas': 2, 'cobrado': 1500, 'gastos': 0, 'actividades': 3},
    'mes_anterior': {
      'altas': 1,
      'cobrado': 3000,
      'gastos': 0,
      'actividades': 3,
    },
    'altas_por_mes': _serie((m) => m % 3),
    'cobros_por_mes': _serie((m) => m * 100),
    'gastos_por_mes': _serie((m) => 50),
    'actividades_por_mes': _serie((m) => m),
    'cargos': {'responsable': 2, 'jugador': 5},
    'metodos': {'tarjeta': 4500},
    'pagos_por_estado': {'confirmado': 3, 'pendiente': 1},
    'categorias': {'partido': 4, 'entrenamiento': 8},
    'proximas': [
      {
        'fecha': '2026-12-20',
        'hora': '10:00',
        'titulo': 'Final de liga',
        'categoria': 'partido',
        'temporada': 'Liga',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> sistema() async => {
    'tareas': [
      {
        'nombre': 'squadra-push',
        'programa': '* * * * *',
        'activa': true,
        'ultima': '2026-12-10T08:00:00Z',
        'ultimo_estado': 'succeeded',
        'ok_24h': 1440,
        'fallos_24h': 0,
      },
    ],
    'cola_push': 0,
    'dispositivos_push': 2,
    'recibos_sin_enviar': 0,
    'almacenamiento': [
      {'bucket': 'fotos-perfil', 'archivos': 3, 'bytes': 90000},
    ],
  };

  @override
  Future<List<TemporadaAdmin>> temporadas() async => [
    (
      id: 't1',
      nombre: 'Liga',
      equipo: 'Leones',
      inicio: DateTime(2026, 9),
      fin: DateTime(2027, 6),
      archivada: false,
      responsable: 'Ana',
      miembros: 2,
      actividades: 12,
      cobrado: 6000,
      gastos: 12000,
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
      bloqueado: false,
      eliminado: false,
    ),
    (
      id: 'u2',
      nombre: 'Luis',
      correo: 'luis@example.com',
      alta: DateTime.utc(2026, 11, 2),
      ultimoAcceso: null,
      temporadas: 1,
      superadmin: false,
      bloqueado: false,
      eliminado: false,
    ),
  ];

  @override
  Future<List<PagoAdmin>> pagos() async => [
    (
      id: 'p1',
      fecha: DateTime.utc(2026, 12, 3),
      temporada: 'Liga',
      pagador: 'Luis',
      concepto: 'Inscripción',
      importe: 2000,
      metodo: 'tarjeta',
      estado: 'confirmado',
    ),
  ];

  @override
  Future<List<AccionAdmin>> registro() async => [
    (
      fecha: DateTime.utc(2026, 12, 10, 9),
      admin: 'Ana',
      accion: 'Archivar temporada',
      objetivo: 'Copa',
      detalle: null,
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

  @override
  Future<void> bloquear(String usuario, bool bloquear) async =>
      bloqueos.add((usuario, bloquear));
}

void main() {
  testWidgets(
    'el panel recorre sus apartados y cada acción pide confirmación',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final admin = _Admin();
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: PanelAdmin(servicio: admin),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> pulsar(Finder boton) async {
        await tester.ensureVisible(boton.first);
        await tester.tap(boton.first);
        await tester.pumpAndSettle();
      }

      // Resumen: cifras con variación, gráficas y listas.
      expect(find.text('Usuarios · 2 altas este mes'), findsOneWidget);
      expect(find.text('+100 %'), findsOneWidget);
      expect(find.text('-50 %'), findsOneWidget);
      expect(find.text('Cobros y gastos'), findsOneWidget);
      expect(find.text('Cobros confirmados'), findsOneWidget); // leyenda
      expect(find.text('Final de liga'), findsOneWidget);

      // Temporadas: archivar y traspasar.
      await pulsar(find.text('Temporadas'));
      await pulsar(find.byTooltip('Acciones de Liga'));
      await pulsar(find.text('Archivar'));
      await pulsar(find.text('Confirmar'));
      expect(admin.archivadas, [('t1', true)]);
      await pulsar(find.byTooltip('Acciones de Liga'));
      await pulsar(find.text('Cambiar responsable'));
      expect(find.text('Ana · Responsable'), findsNothing);
      await pulsar(find.text('Luis · Jugador'));
      await pulsar(find.text('Confirmar'));
      expect(admin.traspasos, [('t1', 'u2')]);

      // Usuarios: el super admin no tiene botón de bloqueo; el resto sí.
      await pulsar(find.text('Usuarios').last);
      expect(find.byTooltip('Bloquear a Ana'), findsNothing);
      await pulsar(find.byTooltip('Bloquear a Luis'));
      await pulsar(find.text('Confirmar'));
      expect(admin.bloqueos, [('u2', true)]);

      // La búsqueda filtra la tabla.
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Sin resultados'), findsOneWidget);

      await pulsar(find.text('Pagos'));
      expect(find.text('Inscripción'), findsOneWidget);
      expect(find.text('Exportar CSV'), findsOneWidget);

      await pulsar(find.text('Registro'));
      expect(find.text('Archivar temporada'), findsOneWidget);

      await pulsar(find.text('Sistema'));
      expect(find.text('squadra-push'), findsOneWidget);
      expect(find.text('Correcta'), findsOneWidget);
    },
  );
}
