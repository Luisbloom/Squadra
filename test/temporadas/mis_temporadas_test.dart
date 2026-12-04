import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/documentos/documento.dart';
import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/mis_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/portada_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../agenda/agenda_de_prueba.dart';

final _datos = DatosTemporada(
  nombre: 'Liga de invierno',
  equipo: 'Sala Sur',
  sede: 'Toledo',
  inicio: DateTime(2026, 9, 1),
  fin: DateTime(2027, 6, 30),
);

class _EquipoLectura implements ServicioEquipo {
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      [
        (
          usuarioId: 'otro',
          nombre: 'Contenido de Plantilla',
          cargo: 'jugador',
          posicion: null,
          dorsal: null,
          puesto: null,
          eliminado: false,
          fotoRevision: null,
        ),
      ];
  @override
  Future<List<InvitacionEquipo>> invitaciones(
    String cuenta,
    String temporada,
  ) async => [];
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

class _GastosLectura implements ServicioGastos {
  @override
  Stream<EventoTesoreria> cambios(String cuenta, String temporada) =>
      const Stream.empty();
  @override
  Future<List<Cuota>> cuotas(String cuenta, String temporada) async => const [];

  @override
  Future<List<Pago>> pagos(String cuenta, String temporada) async => const [];

  @override
  Future<EstadoCaja> caja(String cuenta, String temporada) async =>
      (ingresos: 0, salidas: 0, porCobrar: 0);

  @override
  Future<List<SalidaCaja>> salidas(String cuenta, String temporada) async =>
      const [];

  @override
  Future<List<SaldoMiembro>> saldos(String cuenta, String temporada) async =>
      calcularBalance(await listar(cuenta, temporada), const []);

  @override
  Future<List<Gasto>> listar(String cuenta, String temporada) async => [
    Gasto(
      id: 'gasto',
      autorId: 'otro',
      pagadorId: 'otro',
      concepto: 'Contenido de Gastos',
      importe: 1000,
      fecha: _datos.inicio,
      categoria: CategoriaGasto.balones,
      personalizado: false,
      partes: const [(usuarioId: 'otro', importe: 1000)],
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

class _DocumentosLectura implements ServicioDocumentos {
  @override
  Future<List<Documento>> listar(String cuenta, String temporada) async => [
    Documento(
      id: 'doc',
      autorId: 'otro',
      titulo: 'Contenido de Documentos',
      categoria: CategoriaDocumento.reglamento,
      ruta: '$temporada/doc.pdf',
      tipoMime: 'application/pdf',
      tamano: 1024,
      subidoEl: _datos.inicio,
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

class _Temporadas implements ServicioTemporadas, ServicioSecciones {
  @override
  Future<void> guardarEscudo(
    String usuarioId,
    String id,
    Object imagen,
  ) async {}
  Temporada? actual;
  bool recorte = false, sinLectura = false;
  int creaciones = 0, archivos = 0;
  final ids = <String?>[];
  Completer<void>? espera;
  @override
  Future<List<Temporada>> listar(String usuarioId) async => [?actual];
  @override
  Future<Temporada> leer(String usuarioId, String id) async {
    if (sinLectura) {
      throw const ErrorCuenta('No se pudo consultar la temporada.');
    }
    return actual!;
  }

  @override
  Future<String> crear(
    String usuarioId,
    DatosTemporada datos, {
    String? id,
  }) async {
    ids.add(id);
    creaciones++;
    await espera?.future;
    actual = Temporada(
      id: 'nueva',
      datos: datos,
      cargo: 'responsable',
      archivada: false,
    );
    return actual!.id;
  }

  @override
  Future<void> editar(String usuarioId, String id, DatosTemporada datos) async {
    if (actual!.archivada) {
      throw const PostgrestException(
        message: 'La temporada está archivada.',
        code: 'P0001',
      );
    }
    if (recorte) {
      throw const PostgrestException(
        message: 'Hay actividades fuera de las nuevas fechas de la temporada.',
        code: 'P0001',
      );
    }
    actual = Temporada(
      id: id,
      datos: datos,
      cargo: actual!.cargo,
      archivada: false,
    );
  }

  @override
  Future<void> archivar(String usuarioId, String id, bool archivada) async {
    archivos++;
    actual = Temporada(
      id: id,
      datos: actual!.datos,
      cargo: actual!.cargo,
      archivada: archivada,
    );
  }

  @override
  Future<List<FilaSeccion>> consultar(
    String temporadaId,
    SeccionTemporada seccion,
    int desde,
  ) async => [
    (
      titulo: 'Contenido de ${seccion.etiqueta}',
      detalle: 'Temporada $temporadaId',
    ),
  ];
}

Future<void> _montar(
  WidgetTester tester,
  _Temporadas servicio, {
  Size tamano = const Size(1250, 900),
  double escala = 1,
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: TemaSquadra.tema,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(escala),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: MisTemporadas(
        usuarioId: 'ana',
        correo: 'ana@example.test',
        servicio: servicio,
        servicioSecciones: servicio,
        servicioEquipo: _EquipoLectura(),
        servicioGastos: _GastosLectura(),
        servicioDocumentos: _DocumentosLectura(),
        servicioAgenda: AgendaDePrueba([
          Actividad(
            id: 'actividad',
            autorId: 'ana',
            titulo: 'Contenido de Agenda',
            fecha: _datos.inicio,
            inicio: '19:00',
            categoria: CategoriaActividad.partido,
          ),
        ]),
        alCaducar: () => fail('La sesión es válida'),
        alPerfil: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pulsar(WidgetTester tester, Finder control) async {
  if (control.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      control,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Finder _campo(String etiqueta) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == etiqueta,
);

Future<void> _escribir(
  WidgetTester tester,
  String etiqueta,
  String valor,
) async {
  final campo = _campo(etiqueta);
  await tester.ensureVisible(campo);
  await tester.enterText(campo, valor);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Barlow')
          ..addFont(rootBundle.load('recursos/fuentes/Barlow-Regular.ttf'))
          ..addFont(rootBundle.load('recursos/fuentes/Barlow-Bold.ttf')))
        .load();
    await (FontLoader(
      'Anton',
    )..addFont(rootBundle.load('recursos/fuentes/Anton-Regular.ttf'))).load();
  });
  testWidgets(
    'Inicio usa los titulares del próximo partido y recupera el anterior',
    (tester) async {
      final hoy = DateTime.now();
      Actividad partido(String id, int dias, {bool titular = false}) =>
          Actividad(
            id: id,
            autorId: 'ana',
            titulo: id,
            fecha: hoy.add(Duration(days: dias)),
            inicio: '19:00',
            categoria: CategoriaActividad.partido,
            convocados: {'otro'},
            titulares: titular ? {'otro': 'portero'} : {},
          );
      final agenda = AgendaDePrueba([
        partido('Semifinal', -2),
        partido('Cuartos', -7, titular: true),
        partido('Final', 3, titular: true),
        Actividad(
          id: 'entreno',
          autorId: 'ana',
          titulo: 'Entrenamiento',
          fecha: hoy.add(const Duration(days: 1)),
          inicio: '10:00',
          categoria: CategoriaActividad.entrenamiento,
        ),
      ]);
      addTearDown(agenda.eventos.close);
      SeccionTemporada? destino;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortadaTemporada(
                cuenta: 'ana',
                temporada: Temporada(
                  id: 'copa',
                  datos: _datos,
                  cargo: 'jugador',
                  archivada: false,
                ),
                alIr: (seccion) => destino = seccion,
                servicioAgenda: agenda,
                servicioEquipo: _EquipoLectura(),
                servicioGastos: _GastosLectura(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Próximo partido · Final'), findsOneWidget);
      expect(find.byType(HuecoVacio), findsNWidgets(4));
      expect(find.text('BANQUILLO'), findsNothing);
      agenda.filas['Final'] = Actividad(
        id: 'Final',
        autorId: 'ana',
        titulo: 'Final',
        fecha: hoy.add(const Duration(days: 3)),
        inicio: '19:00',
        categoria: CategoriaActividad.partido,
      );
      agenda.eventos.add(EventoAgenda.revision);
      await tester.pumpAndSettle();
      expect(find.text('Último partido · Semifinal'), findsOneWidget);
      expect(find.byType(HuecoVacio), findsNWidgets(5));
      expect(find.text('BANQUILLO'), findsOneWidget);
      agenda.filas.remove('Semifinal');
      agenda.filas.remove('Cuartos');
      agenda.eventos.add(EventoAgenda.revision);
      await tester.pumpAndSettle();
      expect(find.textContaining(' · 1 integrante'), findsOneWidget);
      expect(find.byType(HuecoVacio), findsNothing);
      await tester.tap(find.text('Equipo completo'));
      expect(destino, SeccionTemporada.miembros);
      agenda.filas.remove('Final');
      agenda.eventos.add(EventoAgenda.revision);
      await tester.pumpAndSettle();
      expect(find.text('Equipo completo'), findsOneWidget);
      // Si el canal se cierra del todo, la portada se vuelve a suscribir.
      expect(agenda.vigilancias, 1);
      agenda.eventos.add(EventoAgenda.desconectada);
      await tester.pump(const Duration(seconds: 9));
      expect(agenda.vigilancias, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(agenda.vigilancias, 2);
      final lecturas = agenda.lecturas;
      agenda.eventos.add(EventoAgenda.conectada);
      await tester.pumpAndSettle();
      expect(agenda.lecturas, greaterThan(lecturas));
    },
  );
  testWidgets(
    'crea desde vacío con teclado, valida ambos días y evita dos envíos',
    (tester) async {
      final temporadas = _Temporadas()..espera = Completer<void>();
      await _montar(tester, temporadas, tamano: const Size(360, 740));
      await _pulsar(tester, find.text('Nueva temporada'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump();
      await _pulsar(tester, find.text('Crear temporada'));
      expect(find.text('Escribe el nombre de la temporada.'), findsOneWidget);
      expect(find.text('Indica la fecha de inicio.'), findsOneWidget);
      await _escribir(tester, 'Nombre de la temporada', '  Copa local ');
      await _escribir(tester, 'Nombre del equipo', 'Sala Norte');
      await _escribir(tester, 'Sede', 'Sevilla');
      await _escribir(tester, 'Fecha de inicio', '31/02/2026');
      await _escribir(tester, 'Fecha de fin', '01/09/2026');
      await _pulsar(tester, find.text('Crear temporada'));
      expect(find.textContaining('fecha válida'), findsOneWidget);
      await _escribir(tester, 'Fecha de inicio', '02/09/2026');
      await _pulsar(tester, find.text('Crear temporada'));
      expect(find.textContaining('igual o posterior'), findsOneWidget);
      await _escribir(tester, 'Fecha de fin', '02/09/2026');
      await tester.ensureVisible(find.text('Crear temporada'));
      final accion = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Crear temporada'),
          )
          .onPressed!;
      accion();
      accion();
      await tester.pump();
      expect(temporadas.creaciones, 1);
      expect(temporadas.ids.single, isNotNull);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      tester.view.resetViewInsets();
      temporadas.espera!.complete();
      await tester.pumpAndSettle();
      expect(temporadas.actual!.datos.nombre, 'Copa local');
      expect(temporadas.actual!.datos.inicio, DateTime(2026, 9, 2));
      expect(temporadas.actual!.datos.descripcion, isNull);
      expect(find.text('Responsable'), findsOneWidget);
      expect(find.text('Editar temporada'), findsOneWidget);
      expect(find.text('Copa local'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'el responsable edita, archiva, consulta las cuatro secciones y reactiva',
    (tester) async {
      final temporadas = _Temporadas()
        ..actual = Temporada(
          id: 'liga',
          datos: _datos,
          cargo: 'responsable',
          archivada: false,
        );
      await _montar(tester, temporadas);
      await _pulsar(tester, find.text(_datos.nombre));
      await _pulsar(tester, find.text('Editar temporada'));
      await _escribir(tester, 'Descripción (opcional)', 'Jornadas de tarde');
      await _pulsar(tester, find.text('Guardar cambios'));
      expect(find.text('Jornadas de tarde'), findsOneWidget);
      await _pulsar(tester, find.text('Archivar temporada'));
      await _pulsar(tester, find.text('Cancelar'));
      expect(temporadas.archivos, 0);
      await _pulsar(tester, find.text('Archivar temporada'));
      await _pulsar(tester, find.text('Archivar'));
      expect(temporadas.actual!.archivada, isTrue);
      expect(find.text('Editar temporada'), findsNothing);
      expect(find.text('Archivada · Solo lectura'), findsOneWidget);
      for (final seccion in SeccionTemporada.values) {
        await _pulsar(tester, find.text(seccion.etiqueta.toUpperCase()).first);
        // Balance no lista filas: calcula los saldos a partir de los gastos.
        expect(
          find.text(
            seccion == SeccionTemporada.balance
                ? 'Gastos y saldos'
                : 'Contenido de ${seccion.etiqueta}',
          ),
          // A 1250 px el resumen lateral repite el último gasto y la plantilla.
          const {
                SeccionTemporada.gastos,
                SeccionTemporada.miembros,
              }.contains(seccion)
              ? findsWidgets
              : findsOneWidget,
        );
      }
      await _pulsar(tester, find.byTooltip('Volver a mis temporadas'));
      // Un solo «Archivadas»: el bloque del menú, que abre la lista.
      expect(find.text('Archivadas'), findsOneWidget);
      expect(find.text(_datos.nombre), findsNothing);
      await _pulsar(tester, find.text('1 temporada · solo lectura'));
      await _pulsar(tester, find.text(_datos.nombre));
      await _pulsar(tester, find.text('Reactivar temporada'));
      expect(find.text('Editar temporada'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // Sin archivadas queda solo el bloque, que explica para qué sirve.
      expect(find.text('Archivadas'), findsOneWidget);
      expect(
        find.text('Aquí quedan las temporadas que cierres, en solo lectura.'),
        findsOneWidget,
      );
      expect(find.text(_datos.nombre), findsOneWidget);
    },
  );

  testWidgets(
    'rechaza el recorte de fechas y conserva el borrador tras un archivo simultáneo',
    (tester) async {
      final temporadas = _Temporadas()
        ..recorte = true
        ..actual = Temporada(
          id: 'liga',
          datos: _datos,
          cargo: 'responsable',
          archivada: false,
        );
      await _montar(tester, temporadas);
      await _pulsar(tester, find.text(_datos.nombre));
      await _pulsar(tester, find.text('Editar temporada'));
      await _escribir(tester, 'Fecha de fin', '01/01/2027');
      await _escribir(tester, 'Nombre del equipo', 'Sur FS');
      await _pulsar(tester, find.text('Guardar cambios'));
      expect(find.textContaining('actividades fuera'), findsOneWidget);
      expect(find.text('01/01/2027'), findsOneWidget);
      expect(temporadas.actual!.datos.fin, _datos.fin);
      await temporadas.archivar('ana', 'liga', true);
      await _pulsar(tester, find.text('Guardar cambios'));
      expect(find.text('La temporada está archivada.'), findsOneWidget);
      expect(find.text('Sur FS'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Editar temporada'), findsNothing);
      expect(find.text('Archivada · Solo lectura'), findsOneWidget);
    },
  );

  testWidgets(
    'reintenta la ficha y respeta los permisos de entrenador y jugador en una pantalla estrecha',
    (tester) async {
      final temporadas = _Temporadas()
        ..sinLectura = true
        ..actual = Temporada(
          id: 'liga',
          datos: _datos,
          cargo: 'entrenador',
          archivada: false,
        );
      await _montar(
        tester,
        temporadas,
        tamano: const Size(360, 740),
        escala: 2,
      );
      await _pulsar(tester, find.text(_datos.nombre));
      await tester.scrollUntilVisible(
        find.text('No se pudo consultar la temporada.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No se pudo consultar la temporada.'), findsOneWidget);
      temporadas.sinLectura = false;
      await _pulsar(tester, find.text('Reintentar'));
      expect(find.text('Entrenador'), findsOneWidget);
      expect(find.text('Editar temporada'), findsNothing);
      expect(find.text('Archivar temporada'), findsNothing);
      temporadas.actual = Temporada(
        id: 'liga',
        datos: _datos,
        cargo: 'jugador',
        archivada: true,
      );
      await _pulsar(tester, find.byTooltip('Actualizar ficha'));
      expect(find.text('Jugador'), findsOneWidget);
      expect(find.text('Reactivar temporada'), findsNothing);
      await _pulsar(tester, find.text('Plantilla'));
      expect(find.text('Contenido de Plantilla'), findsOneWidget);
      tester.view.physicalSize = const Size(360, 320);
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Contenido de Plantilla'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
