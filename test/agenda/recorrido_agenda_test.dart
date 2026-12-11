import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/panel_agenda.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/partido/acta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

import 'agenda_de_prueba.dart';

final _datos = DatosTemporada(
  nombre: 'Copa',
  equipo: 'Sala Sur',
  sede: 'Toledo',
  inicio: DateTime(2026, 11),
  fin: DateTime(2026, 11, 30),
);
Actividad _actividad(
  String id,
  int dia,
  String hora,
  CategoriaActividad categoria, {
  String autor = 'ana',
  String? pabellon,
  Map<String, bool> respuestas = const {},
}) => Actividad(
  id: id,
  autorId: autor,
  pabellon: pabellon,
  respuestas: respuestas,
  titulo: id,
  fecha: DateTime(2026, 11, dia),
  inicio: hora,
  categoria: categoria,
);

Future<void> _montar(
  WidgetTester tester,
  AgendaDePrueba agenda, {
  String cargo = 'capitan',
  bool archivada = false,
  double ancho = 1100,
  VoidCallback? alActualizarFicha,
  Future<bool> Function(Uri)? abrirMapa,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(ancho, 820);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: TemaSquadra.tema,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PanelAgenda(
            cuenta: 'ana',
            temporada: Temporada(
              id: 'liga',
              datos: _datos,
              cargo: cargo,
              archivada: archivada,
            ),
            servicio: agenda,
            abrirMapa: abrirMapa ?? (_) async => true,
            alCaducar: () => fail('La cuenta está activa'),
            alActualizarFicha: alActualizarFicha ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pulsar(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> _escribir(WidgetTester tester, String campo, String texto) async {
  final control = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == campo,
  );
  await tester.ensureVisible(control);
  await tester.enterText(control, texto);
  await tester.pump();
}

Actividad _partidoJugado({Acta? acta, List<String> mvp = const []}) =>
    Actividad(
      id: 'Copa',
      autorId: 'ana',
      titulo: 'Copa',
      fecha: DateTime(2026, 11, 8),
      inicio: '17:00',
      categoria: CategoriaActividad.partido,
      respuestas: const {'ana': true, 'marcos': true},
      convocados: const {'ana', 'marcos'},
      acta: acta,
      mvp: mvp,
    );

void main() {
  testWidgets(
    'la agenda se suscribe al calendario y el enlace se puede cambiar',
    (tester) async {
      final agenda = AgendaDePrueba()
        ..errorEnlace = const ErrorCuenta('No se pudo preparar el enlace.');
      final abiertos = <Uri>[];
      await _montar(
        tester,
        agenda,
        cargo: 'jugador',
        abrirMapa: (uri) async {
          abiertos.add(uri);
          return true;
        },
      );
      await _pulsar(tester, find.text('Añadir a mi calendario'));
      expect(find.text('No se pudo preparar el enlace.'), findsOneWidget);
      agenda.errorEnlace = null;
      await _pulsar(tester, find.text('Reintentar'));
      expect(
        find.text('https://demo.supabase.co/functions/v1/calendario?t=token0'),
        findsOneWidget,
      );
      await _pulsar(tester, find.text('Abrir en mi calendario'));
      await _pulsar(tester, find.text('Google Calendar'));
      expect(
        abiertos.first.toString(),
        'webcal://demo.supabase.co/functions/v1/calendario?t=token0',
      );
      expect(abiertos.last.host, 'calendar.google.com');
      expect(abiertos.last.queryParameters['cid'], abiertos.first.toString());
      await _pulsar(tester, find.text('Cambiar enlace'));
      await _pulsar(
        tester,
        find.widgetWithText(FilledButton, 'Cambiar enlace'),
      );
      expect(agenda.renovaciones, 1);
      expect(
        find.text('Enlace cambiado. El anterior ya no funciona.'),
        findsOneWidget,
      );
      expect(
        find.text('https://demo.supabase.co/functions/v1/calendario?t=token1'),
        findsOneWidget,
      );
    },
  );

  testWidgets('la capitana rellena el acta, ve el error y reintenta', (
    tester,
  ) async {
    final agenda = AgendaDePrueba([_partidoJugado()])
      ..errorActa = const ErrorCuenta('El acta ya está cerrada.');
    await _montar(tester, agenda);
    await _pulsar(tester, find.text('Rellenar acta'));
    await _pulsar(tester, find.byTooltip('Sumar goles a favor'));
    await _pulsar(tester, find.byTooltip('Sumar goles de Marcos'));
    await _pulsar(tester, find.byTooltip('Sumar goles de Marcos'));
    expect(
      find.text('Hay más goles o asistencias que goles a favor.'),
      findsOneWidget,
    );
    await _pulsar(tester, find.byTooltip('Restar goles de Marcos'));
    await _pulsar(tester, find.byTooltip('Sumar asistencias de Ana'));
    await _pulsar(tester, find.text('Guardar acta'));
    expect(find.text('El acta ya está cerrada.'), findsOneWidget);
    agenda.errorActa = null;
    await _pulsar(tester, find.text('Reintentar'));
    expect(find.text('Guardar acta'), findsNothing);
    final (partido, favor, contra, lineas) = agenda.actas.last;
    expect((partido, favor, contra), ('Copa', 1, 0));
    expect(lineas['marcos'], (goles: 1, asistencias: 0));
    expect(lineas['ana'], (goles: 0, asistencias: 1));
  });

  testWidgets('el jugador convocado vota al MVP sin poder votarse', (
    tester,
  ) async {
    final agenda = AgendaDePrueba([
      _partidoJugado(
        acta: Acta(
          golesFavor: 2,
          golesContra: 1,
          votoHasta: DateTime.now().add(const Duration(hours: 5)),
          estadisticas: const {'marcos': (goles: 2, asistencias: 0)},
        ),
      ),
    ]);
    await _montar(tester, agenda, cargo: 'jugador');
    expect(find.text('RESULTADO  2 – 1'), findsOneWidget);
    expect(find.text('Goles: Marcos (2)'), findsOneWidget);
    expect(find.text('Corregir acta'), findsNothing);
    await _pulsar(tester, find.text('Votar MVP'));
    expect(find.widgetWithText(SimpleDialogOption, 'Ana'), findsNothing);
    await _pulsar(tester, find.widgetWithText(SimpleDialogOption, 'Marcos'));
    expect(agenda.votos.single, ('Copa', 'marcos'));
  });

  testWidgets('al cerrar la votación se ve el MVP y ya no se vota', (
    tester,
  ) async {
    final agenda = AgendaDePrueba([
      _partidoJugado(
        acta: Acta(
          golesFavor: 2,
          golesContra: 1,
          votoHasta: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
        mvp: const ['marcos'],
      ),
    ]);
    await _montar(tester, agenda, cargo: 'jugador');
    expect(find.text('MVP · Marcos'), findsOneWidget);
    expect(find.text('Votar MVP'), findsNothing);
    // Con acta la convocatoria es fija: ya no se responde Voy / No voy.
    expect(find.text('Voy'), findsNothing);
    expect(find.text('No voy'), findsNothing);
  });

  testWidgets('el jugador responde y la capitana convoca por partido', (
    tester,
  ) async {
    final agenda = AgendaDePrueba([
      _actividad(
        'Copa',
        8,
        '17:00',
        CategoriaActividad.partido,
        respuestas: {'marcos': true},
      ),
    ]);
    await _montar(tester, agenda, cargo: 'jugador');
    await _pulsar(tester, find.text('Voy'));
    expect(agenda.participaciones.single, ('Copa', true, null));
    expect(find.text('Convocatoria (0/14)'), findsNothing);
    expect(find.text('Marcos'), findsNothing);
    await _montar(tester, agenda);
    await _pulsar(tester, find.text('Convocatoria (0/14)'));
    await _pulsar(tester, find.byTooltip('Opciones de Marcos'));
    await _pulsar(tester, find.text('Convocar'));
    expect(agenda.participaciones.last, ('Copa', true, 'marcos'));
  });
  testWidgets(
    'con la convocatoria llena el cuerpo técnico reordena la espera y convoca por otro',
    (tester) async {
      final llena = {for (var i = 0; i < 14; i++) 'j$i'};
      final agenda = AgendaDePrueba([
        Actividad(
          id: 'Copa',
          autorId: 'ana',
          titulo: 'Copa',
          fecha: DateTime(2026, 11, 8),
          inicio: '17:00',
          categoria: CategoriaActividad.partido,
          respuestas: {
            for (final id in llena) id: true,
            'ana': true,
            'marcos': true,
          },
          convocados: llena,
          espera: const ['ana', 'marcos'],
        ),
      ]);
      await _montar(tester, agenda);
      expect(find.text('Lista de espera · puesto 1'), findsOneWidget);
      await _pulsar(tester, find.text('Convocatoria (14/14) · 2 en espera'));
      await _pulsar(tester, find.byTooltip('Opciones de Marcos'));
      expect(find.text('Bajar en la lista'), findsNothing);
      await _pulsar(tester, find.text('Subir en la lista'));
      expect(agenda.movimientos.single, ('marcos', true));
      await _pulsar(tester, find.text('Convocatoria (14/14) · 2 en espera'));
      await _pulsar(tester, find.byTooltip('Opciones de Marcos'));
      await _pulsar(tester, find.text('Convocar'));
      expect(find.text('¿Quién deja su plaza a Marcos?'), findsOneWidget);
      await _pulsar(tester, find.text('Antiguo miembro').first);
      expect(agenda.participaciones.single, ('Copa', true, 'marcos'));
      expect(agenda.sustituciones.single, 'j0');
    },
  );
  testWidgets(
    'el jugador ve altas, cambios y bajas de otro día sin refrescar y mantiene el filtro',
    (tester) async {
      final agenda = AgendaDePrueba();
      final rutas = <Uri>[];
      await _montar(
        tester,
        agenda,
        cargo: 'jugador',
        abrirMapa: (uri) async {
          rutas.add(uri);
          return true;
        },
      );
      await _pulsar(tester, find.byTooltip('Filtrar por categoría'));
      await _pulsar(tester, find.text('Entrenamiento').last);
      final sesion = _actividad(
        'Presión alta',
        3,
        '19:00',
        CategoriaActividad.entrenamiento,
        pabellon: 'Pista Norte',
      );
      agenda.filas[sesion.id] = sesion;
      agenda.filas['Derbi'] = _actividad(
        'Derbi',
        3,
        '18:00',
        CategoriaActividad.partido,
      );
      agenda.eventos.add(EventoAgenda.revision);
      await tester.pumpAndSettle();
      expect(find.text('Presión alta'), findsOneWidget);
      expect(find.text('Derbi'), findsNothing);
      expect(find.byTooltip('Acciones de Presión alta'), findsNothing);
      await _pulsar(tester, find.text('Cómo llegar'));
      expect(rutas.single.queryParameters['destination'], 'Pista Norte');

      agenda.filas[sesion.id] = Actividad(
        id: sesion.id,
        titulo: sesion.titulo,
        autorId: sesion.autorId,
        inicio: sesion.inicio,
        categoria: sesion.categoria,
        fecha: sesion.fecha,
        pabellon: 'El Prado',
        direccion: 'Calle León & Sol, 2',
      );
      // Un cambio en una sola actividad relee solo esa.
      final lecturas = agenda.lecturas;
      agenda.eventos.add(EventoAgenda.actividad(sesion.id));
      await tester.pumpAndSettle();
      expect(find.text('Entrenamiento · El Prado'), findsOneWidget);
      expect(agenda.lecturas, lecturas + 1);
      expect(agenda.lecturasSueltas.last, {sesion.id});
      await _pulsar(tester, find.text('Cómo llegar'));
      expect(rutas.last.scheme, 'https');
      expect(rutas.last.host, 'www.google.com');
      expect(rutas.last.path, '/maps/dir/');
      expect(rutas.last.queryParameters, {
        'api': '1',
        'destination': 'El Prado, Calle León & Sol, 2',
      });
      agenda.filas.remove(sesion.id);
      agenda.eventos.add(EventoAgenda.actividad(sesion.id));
      await tester.pumpAndSettle();
      expect(find.text('Presión alta'), findsNothing);
      expect(agenda.lecturasSueltas, [
        {sesion.id},
        {sesion.id},
      ]);
      expect(
        find.textContaining('No hay actividades de entrenamiento'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'reconecta, relee al volver a primer plano y descarta lecturas obsoletas',
    (tester) async {
      final agenda = AgendaDePrueba();
      await _montar(tester, agenda, cargo: 'jugador');
      final iniciales = agenda.lecturas;
      agenda.eventos.add(EventoAgenda.desconectada);
      await tester.pumpAndSettle();
      expect(find.textContaining('Reconectando'), findsOneWidget);
      final perdida = _actividad(
        'Reunión recuperada',
        5,
        '20:00',
        CategoriaActividad.reunion,
      );
      agenda.filas[perdida.id] = perdida;
      agenda.esperaLectura = Completer<void>();
      agenda.eventos.add(EventoAgenda.conectada);
      await tester.pump();
      final nueva = _actividad(
        'Tras recuperar',
        6,
        '19:00',
        CategoriaActividad.partido,
      );
      agenda.filas[nueva.id] = nueva;
      for (var i = 0; i < 4; i++) {
        agenda.eventos.add(EventoAgenda.revision);
      }
      await tester.pump();
      agenda.esperaLectura!.complete();
      await tester.pumpAndSettle();
      expect(agenda.lecturas - iniciales, 2);
      expect(find.text('Reunión recuperada'), findsOneWidget);
      expect(find.text('Tras recuperar'), findsOneWidget);
      expect(
        find.text('Conexión recuperada. Agenda actualizada.'),
        findsOneWidget,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      agenda.filas.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Tras recuperar'), findsNothing);
      expect(agenda.eventos.hasListener, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(agenda.eventos.hasListener, isFalse);
    },
  );

  testWidgets(
    'crea y edita en móvil con teclado, valida, reintenta y evita el doble envío',
    (tester) async {
      final agenda = AgendaDePrueba();
      await _montar(tester, agenda, ancho: 360);
      await _pulsar(tester, find.text('Nueva actividad'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump();
      await _pulsar(tester, find.text('Crear actividad'));
      expect(find.text('Escribe un título.'), findsOneWidget);
      expect(find.text('Indica la hora de inicio.'), findsOneWidget);
      await _escribir(tester, 'Título', 'Presión alta');
      await _escribir(tester, 'Fecha', '31/11/2026');
      await _escribir(tester, 'Hora de inicio', '25:40');
      await _pulsar(tester, find.text('Crear actividad'));
      expect(
        find.text('Escribe una fecha válida en formato dd/mm/aaaa.'),
        findsOneWidget,
      );
      expect(
        find.text('Escribe una hora válida en formato hh:mm.'),
        findsOneWidget,
      );
      await _escribir(tester, 'Fecha', '01/12/2026');
      await _escribir(tester, 'Hora de inicio', '18:30');
      await _escribir(tester, 'Hora de fin (opcional)', '18:30');
      await _pulsar(tester, find.text('Crear actividad'));
      expect(find.textContaining('dentro de la temporada'), findsOneWidget);
      expect(find.textContaining('posterior al inicio'), findsOneWidget);
      expect(agenda.guardados, isEmpty);
      await _escribir(tester, 'Fecha', '15/11/2026');
      await _escribir(tester, 'Hora de fin (opcional)', '20:00');
      await _escribir(tester, 'Convocatoria (opcional)', '18:15');
      await _escribir(tester, 'Pabellón (opcional)', 'Central');
      await _escribir(tester, 'Dirección (opcional)', 'Calle Río, 2');
      await _escribir(tester, 'Equipamiento (opcional)', 'Petos rojos');
      await _escribir(tester, 'Notas (opcional)', 'Pista 1');
      agenda.errorEscritura = const ErrorCuenta('Se perdió la conexión.');
      await _pulsar(tester, find.text('Crear actividad'));
      expect(find.text('Se perdió la conexión.'), findsOneWidget);
      expect(find.text('Petos rojos'), findsOneWidget);
      agenda.errorEscritura = null;
      agenda.espera = Completer<void>();
      final guardar = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Crear actividad'),
          )
          .onPressed!;
      guardar();
      guardar();
      await tester.pump();
      expect(agenda.guardados.length, 2);
      expect(agenda.guardados.first.id, agenda.guardados.last.id);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      agenda.espera!.complete();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Convocatoria a las 18:15'), findsOneWidget);
      expect(find.text('Equipamiento: Petos rojos'), findsOneWidget);
      expect(find.text('Calle Río, 2'), findsOneWidget);
      await _pulsar(tester, find.byTooltip('Acciones de Presión alta'));
      await _pulsar(tester, find.text('Editar'));
      expect(find.text('20:00'), findsOneWidget);
      await _escribir(tester, 'Pabellón (opcional)', 'Norte');
      await _pulsar(tester, find.text('Guardar cambios'));
      expect(find.text('Entrenamiento · Norte'), findsOneWidget);
      expect(agenda.filas.values.single.autorId, 'ana');
      await _pulsar(tester, find.byTooltip('Acciones de Presión alta'));
      await _pulsar(tester, find.text('Eliminar'));
      await _pulsar(tester, find.text('Cancelar'));
      expect(agenda.eliminaciones, 0);
      await _pulsar(tester, find.byTooltip('Acciones de Presión alta'));
      await _pulsar(tester, find.text('Eliminar'));
      await _pulsar(tester, find.widgetWithText(FilledButton, 'Eliminar'));
      expect(agenda.filas, isEmpty);
      expect(find.text('Actividad eliminada.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'agrupa por día, ordena por hora, filtra y muestra el día vacío',
    (tester) async {
      final agenda = AgendaDePrueba([
        _actividad(
          'Pista tarde',
          21,
          '19:00',
          CategoriaActividad.entrenamiento,
        ),
        _actividad(
          'Derbi',
          22,
          '20:00',
          CategoriaActividad.partido,
          autor: 'otra',
        ),
        _actividad(
          'Pista mañana',
          21,
          '08:00',
          CategoriaActividad.entrenamiento,
        ),
      ])..errorLectura = const ErrorCuenta('Sin conexión.');
      await _montar(tester, agenda);
      agenda.errorLectura = null;
      await _pulsar(tester, find.text('Reintentar'));
      expect(find.text('Agenda actualizada.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Pista mañana')).dy,
        lessThan(tester.getTopLeft(find.text('Pista tarde')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Pista tarde')).dy,
        lessThan(tester.getTopLeft(find.text('Derbi')).dy),
      );
      expect(find.text('Sábado, 21 de noviembre de 2026'), findsOneWidget);
      expect(find.byTooltip('Acciones de Derbi'), findsNothing);
      await _pulsar(tester, find.byTooltip('Filtrar por categoría'));
      await _pulsar(tester, find.text('Partido').last);
      expect(find.text('Derbi'), findsOneWidget);
      expect(find.text('Pista mañana'), findsNothing);
      await _pulsar(tester, find.text('Todos los días'));
      final picker = find.byType(CalendarDatePicker);
      await _pulsar(
        tester,
        find.descendant(of: picker, matching: find.text('21')),
      );
      await _pulsar(
        tester,
        find.text(
          MaterialLocalizations.of(tester.element(picker)).okButtonLabel,
        ),
      );
      expect(
        find.textContaining(
          'No hay actividades de partido el sábado, 21 de noviembre de 2026.',
        ),
        findsOneWidget,
      );
      await _pulsar(tester, find.byTooltip('Mostrar todos los días'));
      expect(find.text('Derbi'), findsOneWidget);
    },
  );

  testWidgets(
    'el responsable gestiona cualquier autor y el jugador y el archivo mantienen solo lectura',
    (tester) async {
      final agenda = AgendaDePrueba([
        _actividad(
          'Derbi',
          2,
          '18:00',
          CategoriaActividad.partido,
          autor: 'otra',
        ),
      ]);
      await _montar(tester, agenda, cargo: 'responsable');
      expect(find.byTooltip('Acciones de Derbi'), findsOneWidget);
      for (final (cargo, archivada) in [
        ('jugador', false),
        ('responsable', true),
        ('entrenador', true),
      ]) {
        await _montar(tester, agenda, cargo: cargo, archivada: archivada);
        expect(find.text('Derbi'), findsOneWidget);
        expect(find.text('Nueva actividad'), findsNothing);
        expect(find.byTooltip('Acciones de Derbi'), findsNothing);
      }
    },
  );

  for (final motivo in [
    'La temporada está archivada.',
    'No tienes permiso para esta operación.',
  ]) {
    testWidgets(
      'un permiso cambiado durante la edición conserva el borrador y pide refrescar la ficha ($motivo)',
      (tester) async {
        final agenda = AgendaDePrueba([
          _actividad('Derbi', 2, '18:00', CategoriaActividad.partido),
        ]);
        var actualizar = false;
        await _montar(
          tester,
          agenda,
          alActualizarFicha: () => actualizar = true,
        );
        await _pulsar(tester, find.byTooltip('Acciones de Derbi'));
        await _pulsar(tester, find.text('Editar'));
        await _escribir(tester, 'Título', 'Nuevo derbi');
        agenda.errorEscritura = TemporadaSoloLectura(motivo);
        await _pulsar(tester, find.text('Guardar cambios'));
        expect(find.text(motivo), findsOneWidget);
        expect(find.text('Nuevo derbi'), findsOneWidget);
        expect(find.text('Guardar cambios'), findsNothing);
        expect(agenda.filas.values.single.titulo, 'Derbi');
        await _pulsar(tester, find.text('Volver a la agenda'));
        expect(actualizar, isTrue);
      },
    );
  }
}
