import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/admin/panel_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/admin/verificacion_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';

List<Map<String, Object>> _serie(int Function(int) valor) => [
  for (var m = 1; m <= 12; m++)
    {'mes': '2026-${m.toString().padLeft(2, '0')}-01', 'valor': valor(m)},
];

class _Admin implements ServicioAdmin {
  final archivadas = <(String, bool)>[];
  final traspasos = <(String, String)>[];
  final bloqueos = <(String, bool)>[];
  final hechos = <String>[];
  EstadoVerificacion estado = const Verificada();
  int vigencia = 900;
  int entradas = 0;
  int intentosBloqueo = 0;
  Object? errorBloqueo;
  @override
  String? sesionPanel = 'sesion-de-ana';
  final sesiones = StreamController<String?>.broadcast();

  @override
  Stream<String?> get cambiosSesionPanel => sesiones.stream;

  @override
  Future<String> factorPanel() async => 'f1';
  @override
  Future<bool> correoActivo() async => false;
  @override
  Future<void> usarCorreo(bool activar) async {}

  @override
  Future<int> vigenciaPanel() async {
    if (vigencia == 0) throw const CodigoAdminCaducado();
    return vigencia;
  }

  @override
  Future<void> registrarEntrada() async {
    entradas++;
  }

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
    hechos.add('verificar $factor');
    estado = const Verificada();
    vigencia = 900;
  }

  @override
  Future<void> desactivarVerificacion() async => hechos.add('desactivar');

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
      sede: 'Pabellón',
      descripcion: null,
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
  Future<void> bloquear(String usuario, bool bloquear) async {
    intentosBloqueo++;
    final error = errorBloqueo;
    errorBloqueo = null;
    if (error != null) throw error;
    bloqueos.add((usuario, bloquear));
  }

  @override
  Future<void> renombrar(String usuario, String nombre) async =>
      hechos.add('renombrar $usuario $nombre');

  @override
  Future<void> darSuperadmin(String usuario, bool dar) async =>
      hechos.add('superadmin $usuario $dar');

  @override
  Future<void> cerrarSesiones(String usuario) async =>
      hechos.add('sesiones $usuario');

  @override
  Future<void> eliminarUsuario(String usuario) async =>
      hechos.add('eliminar usuario $usuario');

  @override
  Future<void> editarTemporada(
    String temporada, {
    required String nombre,
    required String equipo,
    required String sede,
    required DateTime inicio,
    required DateTime fin,
    String? descripcion,
  }) async => hechos.add('editar $temporada $nombre');

  @override
  Future<void> eliminarTemporada(String temporada) async =>
      hechos.add('eliminar temporada $temporada');

  @override
  Future<void> cambiarCargo(
    String temporada,
    String usuario,
    String cargo,
  ) async => hechos.add('cargo $usuario $cargo');

  @override
  Future<void> quitarMiembro(String temporada, String usuario) async =>
      hechos.add('quitar $usuario');

  @override
  Future<List<ActividadAdmin>> actividades() async => [
    (
      id: 'a1',
      temporadaId: 't1',
      temporada: 'Liga',
      fecha: DateTime(2026, 12, 20),
      hora: '10:00',
      titulo: 'Final de liga',
      categoria: 'partido',
      autor: 'Ana',
      conActa: false,
    ),
  ];

  @override
  Future<void> eliminarActividad(String temporada, String actividad) async =>
      hechos.add('eliminar actividad $actividad');
}

void main() {
  testWidgets('el servidor exige otro código y el panel se oculta al vencer', (
    tester,
  ) async {
    final admin = _Admin()..vigencia = 0;
    await tester.pumpWidget(
      MaterialApp(home: VerificacionAdmin(servicio: admin)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PanelAdmin), findsNothing);
    expect(admin.entradas, 0);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(admin.entradas, 1);
    expect(find.byType(PanelAdmin), findsOneWidget);
    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(find.byType(PanelAdmin), findsNothing);
    expect(find.text('Código de 6 cifras'), findsOneWidget);
  });

  testWidgets('cambiar de sesión cierra también los diálogos del panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final admin = _Admin();
    await tester.pumpWidget(
      MaterialApp(home: VerificacionAdmin(servicio: admin)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usuarios').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Acciones de Luis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar'), findsOneWidget);
    admin.sesionPanel = 'otra-sesion';
    admin.sesiones.add(admin.sesionPanel);
    await tester.pumpAndSettle();
    expect(find.byType(PanelAdmin), findsNothing);
    expect(find.text('Confirmar'), findsNothing);
    expect(admin.bloqueos, isEmpty);
    await admin.sesiones.close();
  });

  for (final (nombre, error, renovar) in [
    ('caducidad', const CodigoAdminCaducado(), true),
    (
      'respuesta incierta',
      const ErrorAdmin('Tiempo de espera agotado.'),
      false,
    ),
  ]) {
    testWidgets('bloqueo ante $nombre', (tester) async {
      tester.view.physicalSize = const Size(1600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final admin = _Admin()..errorBloqueo = error;
      await tester.pumpWidget(
        MaterialApp(home: VerificacionAdmin(servicio: admin)),
      );
      await tester.pumpAndSettle();
      for (final boton in [
        find.text('Usuarios').last,
        find.byTooltip('Acciones de Luis'),
        find.text('Bloquear'),
        find.text('Confirmar'),
      ]) {
        await tester.tap(boton);
        await tester.pumpAndSettle();
      }
      expect(admin.intentosBloqueo, 1);
      expect(admin.bloqueos, isEmpty);
      if (renovar) {
        await tester.enterText(find.byType(TextField), '123456');
        await tester.pumpAndSettle();
        expect(admin.intentosBloqueo, 2);
        expect(admin.bloqueos, [('u2', true)]);
        expect(admin.entradas, 1);
      } else {
        expect(find.text('Tiempo de espera agotado.'), findsOneWidget);
      }
    });
  }

  for (final (titulo, estado, conQr) in [
    ('la primera vez enseña el QR', const SinVerificacion(), true),
    ('después pide solo el código', const FaltaCodigo('f1'), false),
  ]) {
    testWidgets('verificación en dos pasos: $titulo', (tester) async {
      tester.view.physicalSize = const Size(1600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final admin = _Admin()..estado = estado;
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: VerificacionAdmin(servicio: admin),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Código QR para la app de verificación'),
        conQr ? findsOneWidget : findsNothing,
      );
      expect(find.byType(PanelAdmin), findsNothing);

      // Un código incorrecto no deja pasar.
      await tester.enterText(find.byType(TextField), '000000');
      await tester.pumpAndSettle();
      expect(find.text('Código incorrecto.'), findsOneWidget);
      expect(find.byType(PanelAdmin), findsNothing);

      await tester.enterText(find.byType(TextField), '123456');
      await tester.pumpAndSettle();
      expect(admin.hechos, ['verificar f1']);
      expect(find.byType(PanelAdmin), findsOneWidget);
    });
  }

  testWidgets('el panel recorre sus apartados y cada acción pide confirmación', (
    tester,
  ) async {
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

    // Plantilla: cambiar cargo y quitar.
    await pulsar(find.byTooltip('Acciones de Liga'));
    await pulsar(find.text('Plantilla y cargos'));
    await pulsar(find.byTooltip('Acciones de Luis'));
    await pulsar(find.text('Pasar a Capitán'));
    expect(admin.hechos.last, 'cargo u2 capitan');
    await pulsar(find.byTooltip('Acciones de Luis'));
    await pulsar(find.text('Quitar de la temporada'));
    await pulsar(find.text('Confirmar'));
    expect(admin.hechos.last, 'quitar u2');
    await pulsar(find.text('Cerrar'));

    // Eliminar una temporada exige escribir ELIMINAR.
    await pulsar(find.byTooltip('Acciones de Liga'));
    await pulsar(find.text('Eliminar temporada'));
    final borrar = find.widgetWithText(FilledButton, 'Eliminar');
    expect(tester.widget<FilledButton>(borrar).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'ELIMINAR');
    await tester.pumpAndSettle();
    await pulsar(borrar);
    expect(admin.hechos.last, 'eliminar temporada t1');

    // Actividades.
    await pulsar(find.text('Actividades').first);
    await pulsar(find.byTooltip('Eliminar Final de liga'));
    await pulsar(find.text('Confirmar'));
    expect(admin.hechos.last, 'eliminar actividad a1');

    // Usuarios: el administrador no se puede bloquear ni eliminar; el resto sí.
    await pulsar(find.text('Usuarios').last);
    await pulsar(find.byTooltip('Acciones de Ana'));
    expect(find.text('Bloquear'), findsNothing);
    expect(find.text('Quitar administrador'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await pulsar(find.byTooltip('Acciones de Luis'));
    await pulsar(find.text('Bloquear'));
    await pulsar(find.text('Confirmar'));
    expect(admin.bloqueos, [('u2', true)]);
    await pulsar(find.byTooltip('Acciones de Luis'));
    await pulsar(find.text('Eliminar cuenta'));
    await tester.enterText(find.byType(TextField).last, 'ELIMINAR');
    await tester.pumpAndSettle();
    await pulsar(find.widgetWithText(FilledButton, 'Eliminar'));
    expect(admin.hechos.last, 'eliminar usuario u2');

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
  });
}
