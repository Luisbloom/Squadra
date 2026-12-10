import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/puerta_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

import '../agenda/agenda_de_prueba.dart';

const _codigo = 'a1a1a1a1-1234-4567-87ab-0123456789ab';
const _correo = 'ana@example.test';
final _datos = DatosTemporada(
  nombre: 'Copa de invierno',
  equipo: 'Sala Sur',
  sede: 'Toledo',
  inicio: DateTime(2026, 9),
  fin: DateTime(2027, 6),
);

class _Temporadas extends Fake implements ServicioTemporadas {
  _Temporadas(this.club);
  final _Club club;
  @override
  Future<List<Temporada>> listar(String cuenta) async => [
    if (club.plantilla.containsKey(cuenta)) await leer(cuenta, 'liga'),
  ];
  @override
  Future<Temporada> leer(String cuenta, String id) async => Temporada(
    id: id,
    datos: _datos,
    cargo: club.plantilla[cuenta]!,
    archivada: club.archivada,
  );
}

class _Club extends Fake
    implements ServicioCuenta, ServicioEquipo, ServicioSecciones {
  _Club([this.inicial = 'lucia']);
  final String inicial;
  final sesiones = StreamController<SesionCuenta?>.broadcast();
  final plantilla = <String, String>{
    'lucia': 'responsable',
    'marcos': 'jugador',
  };
  final nombres = {'lucia': 'Lucía', 'marcos': 'Marcos', 'ana': 'Ana'};
  final invitadas = <String>[];
  final codigos = <String>[];
  String estado = 'pendiente', cargoInvitado = 'capitan';
  bool archivada = false,
      sinRed = false,
      existeInvitacion = false,
      perderRespuesta = false;
  Completer<void>? esperaCreacion, esperaAceptacion;
  int aceptaciones = 0, revocaciones = 0;

  @override
  Stream<SesionCuenta?> observarSesion() async* {
    yield SesionCuenta(inicial, '$inicial@example.test');
    yield* sesiones.stream;
  }

  @override
  Future<String> leerNombre(String id) async => nombres[id]!;
  @override
  Future<void> salir() async => sesiones.add(null);
  @override
  Future<void> entrar(String correo, String clave) async =>
      sesiones.add(SesionCuenta(correo.split('@').first, correo));

  @override
  Future<List<FilaSeccion>> consultar(
    String temporada,
    SeccionTemporada seccion,
    int desde,
  ) async => [];
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async {
    if (sinRed) throw const ErrorCuenta('Sin conexión con la plantilla.');
    return [
      for (final miembro in plantilla.entries)
        (
          usuarioId: miembro.key,
          nombre: nombres[miembro.key]!,
          cargo: miembro.value,
          posicion: null,
          dorsal: null,
          puesto: null,
          eliminado: false,
          fotoRevision: null,
        ),
    ];
  }

  @override
  Future<List<InvitacionEquipo>> invitaciones(
    String cuenta,
    String temporada,
  ) async {
    invitadas.add(cuenta);
    if (plantilla[cuenta] != 'responsable') throw StateError('Acceso indebido');
    return [
      if (existeInvitacion)
        (
          id: 'pase',
          correo: _correo,
          cargo: cargoInvitado,
          estado: estado,
          caducaEl: DateTime(2026, 11, 27),
        ),
    ];
  }

  @override
  Future<String> crear(
    String cuenta,
    String temporada,
    String correo,
    String cargo,
    String codigo,
  ) async {
    if (archivada) {
      throw const TemporadaSoloLectura('La temporada está archivada.');
    }
    expect(correo, _correo);
    codigos.add(codigo);
    await esperaCreacion?.future;
    existeInvitacion = true;
    cargoInvitado = cargo;
    if (perderRespuesta) {
      perderRespuesta = false;
      throw const ErrorCuenta(
        'No se recibió la respuesta. Vuelve a intentarlo.',
      );
    }
    return 'pase';
  }

  @override
  Future<String> aceptar(String cuenta, String codigo) async {
    aceptaciones++;
    expect(codigo, _codigo);
    await esperaAceptacion?.future;
    if (cuenta != 'ana') {
      throw const ErrorCuenta('La invitación pertenece a otra cuenta.');
    }
    if (estado == 'caducada') {
      throw const ErrorCuenta('La invitación ha caducado.');
    }
    if (estado == 'revocada') {
      throw const ErrorCuenta('La invitación está revocada.');
    }
    if (archivada) {
      throw const TemporadaSoloLectura('La temporada está archivada.');
    }
    plantilla.putIfAbsent(cuenta, () => cargoInvitado);
    estado = 'aceptada';
    return 'liga';
  }

  @override
  Future<void> cambiarCargo(
    String cuenta,
    String temporada,
    String usuario,
    String cargo,
  ) async {
    if (archivada) {
      throw const TemporadaSoloLectura('La temporada está archivada.');
    }
    plantilla[usuario] = cargo;
  }

  @override
  Future<void> cederResponsable(
    String cuenta,
    String temporada,
    String usuario,
  ) async {
    plantilla[cuenta] = plantilla[usuario]!;
    plantilla[usuario] = 'responsable';
  }

  @override
  Future<void> revocar(String cuenta, String temporada, String id) async {
    expect(id, 'pase');
    revocaciones++;
    estado = 'revocada';
  }
}

Future<void> _montar(
  WidgetTester tester,
  _Club club, {
  Size tamano = const Size(1250, 900),
  double escala = 1,
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(club.sesiones.close);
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
      home: PuertaCuenta(
        servicio: club,
        servicioTemporadas: _Temporadas(club),
        servicioSecciones: club,
        servicioEquipo: club,
        servicioAgenda: AgendaDePrueba(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pulsar(WidgetTester tester, Finder control) async {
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

Future<void> _abrirEquipo(WidgetTester tester) async {
  await _pulsar(tester, find.text(_datos.nombre));
  // Pestaña de la barra en portátil (en mayúsculas) o botón de la barra de móvil.
  final pestana = find.text('PLANTILLA');
  await _pulsar(
    tester,
    pestana.evaluate().isNotEmpty ? pestana.first : find.text('Plantilla'),
  );
}

Future<void> _elegirCargo(WidgetTester tester, String nuevo) async {
  await _pulsar(tester, find.byType(DropdownButtonFormField<String>));
  await _pulsar(tester, find.text(nuevo).last);
}

void main() {
  testWidgets(
    'el responsable genera un código con teclado, reintenta el mismo envío y copia el código',
    (tester) async {
      final club = _Club()
        ..perderRespuesta = true
        ..esperaCreacion = Completer<void>();
      await _montar(tester, club, tamano: const Size(390, 844));
      await _abrirEquipo(tester);
      expect(find.text('Equipo completo'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^En pista:')), findsNothing);
      await _pulsar(tester, find.text('Invitaciones'));
      expect(
        find.text('Aún no hay invitaciones para esta temporada.'),
        findsOneWidget,
      );
      await _pulsar(tester, find.text('Invitar al equipo'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 270);
      await tester.pump();
      await _pulsar(tester, find.text('Crear invitación'));
      expect(find.text('Escribe un correo válido.'), findsOneWidget);
      await _escribir(
        tester,
        'Correo de la persona invitada',
        '  ANA@example.test  ',
      );
      await _elegirCargo(tester, 'Capitán · Editor');
      final crear = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Crear invitación'),
          )
          .onPressed!;
      crear();
      crear();
      await tester.pump();
      expect(club.codigos.length, 1);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      club.esperaCreacion!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('No se recibió la respuesta'), findsOneWidget);
      await _pulsar(tester, find.text('Crear invitación'));
      expect(club.codigos[1], club.codigos[0]);
      expect(esCodigoInvitacion(club.codigos[0]), isTrue);
      expect(club.cargoInvitado, 'capitan');
      expect(find.text('Invitación creada'), findsOneWidget);
      final visible = mostrarCodigoInvitacion(club.codigos.first);
      expect(visible, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}$')));
      expect(find.text(visible), findsOneWidget);
      expect(
        find.bySemanticsLabel('Código de invitación · $visible'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Código QR de la invitación'),
        findsOneWidget,
      );
      String? copiado;
      final mensajero = tester.binding.defaultBinaryMessenger;
      mensajero.setMockMethodCallHandler(SystemChannels.platform, (
        llamada,
      ) async {
        if (llamada.method == 'Clipboard.setData') {
          copiado = llamada.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => mensajero.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _pulsar(tester, find.text('Copiar código'));
      expect(copiado, visible);
      expect(find.text('Código copiado'), findsOneWidget);
      await _pulsar(tester, find.text('Copiar enlace'));
      expect(copiado, 'https://squadra.lmpablos.com/#/unirse/$visible');
      expect(leerCodigoInvitacion(copiado!), club.codigos.first);
      tester.view.resetViewInsets();
      await _pulsar(tester, find.text('Volver al equipo'));
      await _pulsar(tester, find.text('Invitaciones'));
      expect(find.text(_correo), findsOneWidget);
      expect(find.textContaining('Pendiente · Caduca el'), findsOneWidget);
      expect(find.text(visible), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'el destinatario cambia de cuenta desde el error y vuelve a Mis temporadas ya incorporado',
    (tester) async {
      final club = _Club('marcos')..existeInvitacion = true;
      await _montar(tester, club);
      await _pulsar(tester, find.text('Unirse con código'));
      expect(find.textContaining('marcos@example.test'), findsOneWidget);
      await _pulsar(tester, find.text('Unirme al equipo'));
      expect(
        find.text(
          'Escribe el código de 8 caracteres (por ejemplo, K7QM-2XPA).',
        ),
        findsOneWidget,
      );
      expect(club.aceptaciones, 0);
      await _escribir(tester, 'Código de invitación', _codigo);
      await _pulsar(tester, find.text('Unirme al equipo'));
      expect(
        find.text('La invitación pertenece a otra cuenta.'),
        findsOneWidget,
      );
      expect(club.estado, 'pendiente');
      await _pulsar(tester, find.text('Ir a mi perfil'));
      await _pulsar(tester, find.text('Cerrar sesión'));
      await _escribir(tester, 'Correo electrónico', _correo);
      await _escribir(tester, 'Contraseña', 'clave-ana');
      await _pulsar(tester, find.text('Entrar'));
      expect(find.text(_datos.nombre), findsNothing);
      await _pulsar(tester, find.text('Unirse con código'));
      expect(
        tester
            .widget<TextField>(_campo('Código de invitación'))
            .controller!
            .text,
        isEmpty,
      );
      await _escribir(tester, 'Código de invitación', _codigo.toUpperCase());
      club.esperaAceptacion = Completer<void>();
      final unirse = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Unirme al equipo'),
          )
          .onPressed!;
      unirse();
      unirse();
      await tester.pump();
      expect(club.aceptaciones, 2);
      club.esperaAceptacion!.complete();
      await tester.pumpAndSettle();
      // Antes de entrar se abre la carta del nuevo fichaje.
      expect(find.text('¡NUEVO FICHAJE!'), findsOneWidget);
      await _pulsar(tester, find.text('Entrar al vestuario'));
      expect(find.text('Ya formas parte del equipo.'), findsOneWidget);
      expect(find.text('Ana · Tú'), findsOneWidget);
      expect(find.text('Capitán · Editor'), findsOneWidget);
      expect(find.text('Invitaciones'), findsNothing);
      expect(club.invitadas, isEmpty);
      await _pulsar(tester, find.byTooltip('Volver a mis temporadas'));
      expect(find.text(_datos.nombre), findsOneWidget);
      // La tarjeta muestra solo el cargo deportivo; el permiso va dentro.
      expect(find.text('Capitán'), findsOneWidget);
      expect(find.text('Editor'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'la plantilla reintenta la lectura, cambia el cargo y revoca solo las pendientes',
    (tester) async {
      final club = _Club()
        ..existeInvitacion = true
        ..sinRed = true;
      await _montar(tester, club);
      await _abrirEquipo(tester);
      expect(find.text('Sin conexión con la plantilla.'), findsOneWidget);
      await _pulsar(tester, find.text('Invitaciones'));
      expect(find.text(_correo), findsOneWidget);
      await _pulsar(tester, find.text('Equipo completo'));
      club.sinRed = false;
      await _pulsar(tester, find.text('Reintentar'));
      expect(find.byTooltip('Cambiar cargo de Lucía'), findsNothing);
      await _pulsar(tester, find.byTooltip('Cambiar cargo de Marcos'));
      await _elegirCargo(tester, 'Entrenador · Editor');
      await _pulsar(tester, find.text('Guardar cargo'));
      expect(club.plantilla['marcos'], 'entrenador');
      expect(find.text('Entrenador · Editor'), findsOneWidget);
      await _pulsar(tester, find.text('Invitaciones'));
      final revocar = find.byTooltip('Revocar invitación a $_correo');
      await _pulsar(tester, revocar);
      await _pulsar(tester, find.text('Cancelar'));
      expect(club.revocaciones, 0);
      await _pulsar(tester, find.text('Invitaciones'));
      await _pulsar(tester, revocar);
      await _pulsar(tester, find.text('Revocar'));
      expect(club.revocaciones, 1);
      await _pulsar(tester, find.text('Invitaciones'));
      expect(find.text('Capitán · Revocada'), findsOneWidget);
      expect(revocar, findsNothing);
      for (final (estado, etiqueta) in [
        ('caducada', 'Caducada el'),
        ('aceptada', 'Aceptada'),
      ]) {
        club.estado = estado;
        await _pulsar(tester, find.byTooltip('Actualizar equipo'));
        await _pulsar(tester, find.text('Invitaciones'));
        expect(find.textContaining(etiqueta), findsOneWidget);
        expect(revocar, findsNothing);
      }
    },
  );

  testWidgets(
    'el responsable cede el cargo, también con la temporada archivada',
    (tester) async {
      final club = _Club();
      await _montar(tester, club);
      await _abrirEquipo(tester);
      club.archivada = true;
      await _pulsar(tester, find.byTooltip('Actualizar equipo'));
      expect(find.text('Archivada · Solo lectura'), findsOneWidget);
      expect(find.byTooltip('Cambiar cargo de Marcos'), findsNothing);
      final ceder = find.byTooltip('Ceder el cargo de responsable a Marcos');
      await _pulsar(tester, ceder);
      await _pulsar(tester, find.text('Cancelar'));
      expect(club.plantilla['marcos'], 'jugador');
      await _pulsar(tester, ceder);
      await _pulsar(tester, find.text('Ceder el cargo'));
      expect(club.plantilla, {'lucia': 'jugador', 'marcos': 'responsable'});
      expect(ceder, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'el archivo simultáneo conserva el borrador y al volver oculta las escrituras',
    (tester) async {
      final club = _Club()..existeInvitacion = true;
      await _montar(tester, club, tamano: const Size(360, 740), escala: 1.6);
      await _abrirEquipo(tester);
      await _pulsar(tester, find.text('Invitar al equipo'));
      await _escribir(tester, 'Correo de la persona invitada', _correo);
      club.archivada = true;
      // En la ventana emergente el campo con el foco se mantiene a la vista;
      // se suelta como al tocar fuera para llegar al botón de abajo.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await _pulsar(tester, find.text('Crear invitación'));
      expect(find.text('La temporada está archivada.'), findsOneWidget);
      // El borrador sigue en el campo (detrás, en la lista, está la invitación
      // que ya existía).
      expect(
        find.descendant(
          of: find.byType(TextField),
          matching: find.text(_correo),
        ),
        findsOneWidget,
      );
      await _pulsar(tester, find.text('Volver al equipo'));
      expect(find.text('Archivada · Solo lectura'), findsOneWidget);
      expect(find.text('Invitar al equipo'), findsNothing);
      expect(find.byTooltip('Cambiar cargo de Marcos'), findsNothing);
      expect(find.byTooltip('Revocar invitación a $_correo'), findsNothing);
      await _pulsar(tester, find.text('Invitaciones'));
      expect(find.text(_correo), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'distingue caducada, revocada y archivada y descarta una respuesta al cambiar de sesión',
    (tester) async {
      final club = _Club('ana');
      await _montar(tester, club);
      await _pulsar(tester, find.text('Unirse con código'));
      await _escribir(tester, 'Código de invitación', _codigo);
      for (final (estado, mensaje) in [
        ('caducada', 'La invitación ha caducado.'),
        ('revocada', 'La invitación está revocada.'),
        ('pendiente', 'La temporada está archivada.'),
      ]) {
        club.estado = estado;
        club.archivada = estado == 'pendiente';
        await _pulsar(tester, find.text('Unirme al equipo'));
        expect(find.text(mensaje), findsOneWidget);
        expect(find.text(_codigo), findsOneWidget);
      }
      club.archivada = false;
      club.esperaAceptacion = Completer<void>();
      await tester.tap(find.text('Unirme al equipo'));
      await tester.pump();
      club.sesiones.add(const SesionCuenta('marcos', 'marcos@example.test'));
      await tester.pumpAndSettle();
      club.esperaAceptacion!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Mis temporadas'), findsOneWidget);
      expect(find.text('Ya formas parte del equipo.'), findsNothing);
      expect(find.text(_codigo), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
