import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/puerta_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

const _ana = SesionCuenta('ana', 'ana@example.test');
const _luis = SesionCuenta('luis', 'luis@example.test');
final _temporada = Temporada(
  id: 'liga',
  cargo: 'capitan',
  archivada: false,
  datos: DatosTemporada(
    nombre: 'Liga de otoño',
    equipo: 'Sala Norte',
    sede: 'Madrid',
    inicio: DateTime(2026, 9, 1),
    fin: DateTime(2026, 12, 16),
  ),
);

class _CuentaMemoria extends Fake
    implements ServicioCuenta, ServicioTemporadas {
  _CuentaMemoria([this.inicial]);
  final SesionCuenta? inicial;
  final eventos = StreamController<SesionCuenta?>.broadcast();
  final perfiles = {'ana': 'Ana', 'luis': 'Luis'};
  Future<List<Temporada>> Function(String)? consulta;
  Completer<void>? espera;
  bool denegarPerfil = false;
  int envios = 0;
  String? correoRecibido;
  String? nombreRegistrado;
  String? claveNueva;

  @override
  Stream<SesionCuenta?> observarSesion() async* {
    yield inicial;
    yield* eventos.stream;
  }

  @override
  Future<void> entrar(String correo, String clave) async {
    if (clave == 'erronea') {
      throw const ErrorCuenta('El correo o la contraseña son incorrectos.');
    }
    eventos.add(correo == _ana.correo ? _ana : _luis);
  }

  @override
  Future<void> entrarConGoogle() async => eventos.add(_ana);

  @override
  Future<bool> registrar(String nombre, String correo, String clave) async {
    nombreRegistrado = nombre;
    correoRecibido = correo;
    return false;
  }

  @override
  Future<void> pedirEnlace(String correo) async {
    envios++;
    correoRecibido = correo;
    await espera?.future;
  }

  @override
  Future<void> cambiarClave(String id, String clave) async =>
      claveNueva = clave;
  @override
  Future<String> leerNombre(String id) async => perfiles[id]!;
  @override
  Future<void> guardarNombre(String id, String nombre) async {
    if (denegarPerfil) throw const SesionCaducada();
    perfiles[id] = nombre;
  }

  @override
  Future<List<Temporada>> listar(String id) async => consulta != null
      ? consulta!(id)
      : id == 'ana'
      ? [_temporada]
      : [];
  @override
  Future<void> salir() async => eventos.add(null);

  final correos = <bool>[];

  @override
  Future<void> enviarCodigoCorreo({required bool perdiLaApp}) async =>
      correos.add(perdiLaApp);

  @override
  Future<void> confirmarCodigoCorreo(String codigo) async {
    if (codigo != '654321') {
      throw const ErrorCuenta('Código incorrecto. Revisa el último correo.');
    }
    eventos.add(_ana);
  }

  @override
  Future<void> confirmarCodigo(String codigo) async {
    if (codigo != '123456') {
      throw const ErrorCuenta(
        'Código incorrecto o caducado. Prueba con el siguiente.',
      );
    }
    eventos.add(_ana);
  }
}

Future<void> _montar(
  WidgetTester tester,
  _CuentaMemoria servicio, {
  Size tamano = const Size(1250, 900),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(servicio.eventos.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: TemaSquadra.tema,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: PuertaCuenta(servicio: servicio, servicioTemporadas: servicio),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _pulsar(WidgetTester tester, String texto) async {
  final control = find.text(texto);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

const _casilla =
    'Tengo 14 años o más y acepto los Términos de uso y la Política de privacidad.';

Finder _campo(String etiqueta) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == etiqueta,
);

void main() {
  for (final alta in [false, true]) {
    testWidgets(
      'Google abre la sesión sin rellenar el formulario (alta: $alta)',
      (tester) async {
        await _montar(tester, _CuentaMemoria());
        if (alta) await _pulsar(tester, 'Crear una cuenta');
        await _pulsar(tester, 'Continuar con Google');
        await tester.pumpAndSettle();
        expect(find.text('Liga de otoño'), findsWidgets);
      },
    );
  }
  testWidgets('abre el acceso y Atrás vuelve un paso cada vez', (tester) async {
    await _montar(tester, _CuentaMemoria());
    expect(_campo('Correo electrónico'), findsOneWidget);
    await tester.enterText(_campo('Correo electrónico'), _ana.correo);
    await _pulsar(tester, 'Crear una cuenta');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('ENTRAR AL CLUB'), findsOneWidget);
    expect(
      tester.widget<TextField>(_campo('Correo electrónico')).controller!.text,
      _ana.correo,
    );
    await _pulsar(tester, '¿Olvidaste tu contraseña?');
    await _pulsar(tester, 'Volver al acceso');
    expect(find.text('ENTRAR AL CLUB'), findsOneWidget);
  });

  testWidgets(
    'con app de verificación, pide el código antes de abrir el club',
    (tester) async {
      final cuenta = _CuentaMemoria(
        const SesionCuenta('ana', 'ana@example.test', faltaCodigo: true),
      );
      await _montar(tester, cuenta);
      expect(find.text('Verificación en dos pasos'), findsOneWidget);
      expect(find.text('Liga de otoño'), findsNothing);
      await tester.enterText(_campo('Código de 6 cifras'), '000000');
      await tester.pumpAndSettle();
      expect(
        find.text('Código incorrecto o caducado. Prueba con el siguiente.'),
        findsOneWidget,
      );
      await tester.enterText(_campo('Código de 6 cifras'), '123456');
      await tester.pumpAndSettle();
      expect(find.text('Liga de otoño'), findsWidgets);
    },
  );

  testWidgets('con app y correo, elige método; con el móvil perdido, entra por '
      'correo', (tester) async {
    final cuenta = _CuentaMemoria(
      const SesionCuenta(
        'ana',
        'ana@example.test',
        faltaCodigo: true,
        conCorreo: true,
      ),
    );
    await _montar(tester, cuenta);
    expect(find.text('Recibir un código por correo'), findsOneWidget);
    await _pulsar(tester, '¿Has perdido el móvil?');
    expect(_campo('Código de 6 cifras'), findsNothing);
    await _pulsar(tester, 'Enviar código a mi correo');
    expect(cuenta.correos, [true]);
    await tester.enterText(_campo('Código de 6 cifras'), '000000');
    await tester.pumpAndSettle();
    expect(
      find.text('Código incorrecto. Revisa el último correo.'),
      findsOneWidget,
    );
    await _pulsar(tester, 'Usar mi app de verificación');
    await _pulsar(tester, 'Recibir un código por correo');
    await _pulsar(tester, 'Enviar código a mi correo');
    expect(cuenta.correos, [true, false]);
    await tester.enterText(_campo('Código de 6 cifras'), '654321');
    await tester.pumpAndSettle();
    expect(find.text('Liga de otoño'), findsWidgets);
  });

  testWidgets('solo con correo, no ofrece la app', (tester) async {
    await _montar(
      tester,
      _CuentaMemoria(
        const SesionCuenta(
          'ana',
          'ana@example.test',
          faltaCodigo: true,
          conApp: false,
          conCorreo: true,
        ),
      ),
    );
    expect(find.text('Enviar código a mi correo'), findsOneWidget);
    expect(find.text('Usar mi app de verificación'), findsNothing);
    expect(find.text('¿Has perdido el móvil?'), findsNothing);
  });

  testWidgets('al recuperar la contraseña, el código va antes que la clave', (
    tester,
  ) async {
    await _montar(
      tester,
      _CuentaMemoria(
        const SesionCuenta(
          'ana',
          'ana@example.test',
          recuperando: true,
          faltaCodigo: true,
        ),
      ),
    );
    expect(find.text('Verificación en dos pasos'), findsOneWidget);
    expect(find.text('Nueva contraseña'), findsNothing);
  });

  testWidgets('un error de enlace muestra el motivo en acceso', (tester) async {
    final cuenta = _CuentaMemoria();
    await _montar(tester, cuenta);
    cuenta.eventos.addError(const ErrorCuenta('Solicita un enlace nuevo.'));
    await tester.pumpAndSettle();
    expect(find.text('Solicita un enlace nuevo.'), findsOneWidget);
    expect(_campo('Correo electrónico'), findsOneWidget);
  });

  testWidgets(
    'el alta valida cada campo con teclado y espera confirmación de correo',
    (tester) async {
      final cuenta = _CuentaMemoria();
      await _montar(tester, cuenta, tamano: const Size(360, 740));
      await _pulsar(tester, 'Crear una cuenta');
      await _pulsar(tester, 'Crear cuenta');
      expect(
        find.text('Escribe el nombre que verá tu equipo.'),
        findsOneWidget,
      );
      expect(find.text('Escribe un correo válido.'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pump();
      await tester.enterText(_campo('Nombre visible'), '  María  ');
      await tester.enterText(
        _campo('Correo electrónico'),
        'maria@example.test ',
      );
      await tester.enterText(_campo('Contraseña'), '1234567');
      await _pulsar(tester, 'Crear cuenta');
      expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);
      await tester.enterText(_campo('Contraseña'), 'un-secreto');
      // Sin la casilla de edad y textos legales no se crea la cuenta.
      await _pulsar(tester, 'Crear cuenta');
      expect(
        find.text('Para crear la cuenta tienes que aceptarlo.'),
        findsOneWidget,
      );
      expect(cuenta.nombreRegistrado, isNull);
      await _pulsar(tester, _casilla);
      await _pulsar(tester, 'Crear cuenta');
      await tester.pumpAndSettle();
      expect(
        (cuenta.nombreRegistrado, cuenta.correoRecibido),
        ('María', 'maria@example.test'),
      );
      expect(find.textContaining('confirmar la cuenta'), findsOneWidget);
      expect(find.text('ENTRAR AL CLUB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'perder o repetir una pulsación de recuperación no duplica el envío',
    (tester) async {
      final cuenta = _CuentaMemoria()..espera = Completer<void>();
      await _montar(tester, cuenta);
      await _pulsar(tester, '¿Olvidaste tu contraseña?');
      await tester.enterText(_campo('Correo electrónico'), _ana.correo);
      final accion = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .onPressed!;
      accion();
      accion();
      await tester.pump();
      expect(cuenta.envios, 1);
      expect(cuenta.correoRecibido, _ana.correo);
      cuenta.espera!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('recibirás un enlace'), findsOneWidget);
    },
  );

  testWidgets(
    'un enlace abre la nueva clave y actualizarla da acceso a la temporada',
    (tester) async {
      final cuenta = _CuentaMemoria();
      await _montar(tester, cuenta);
      cuenta.eventos.add(SesionCuenta(_ana.id, _ana.correo, recuperando: true));
      await tester.pumpAndSettle();
      expect(find.text('NUEVA CONTRASEÑA'), findsOneWidget);
      expect(find.text('Mis temporadas'), findsNothing);
      await tester.enterText(_campo('Contraseña'), 'clave-nueva');
      await _pulsar(tester, 'Guardar contraseña');
      await tester.pumpAndSettle();
      expect(cuenta.claveNueva, 'clave-nueva');
      expect(find.text(_temporada.datos.nombre), findsOneWidget);
    },
  );

  testWidgets(
    'sesión restaurada, edición de nombre, salida y entrada con otra cuenta',
    (tester) async {
      final cuenta = _CuentaMemoria(_ana);
      await _montar(tester, cuenta);
      expect(find.text(_temporada.datos.nombre), findsOneWidget);
      expect(find.textContaining('Capitán'), findsOneWidget);
      await _pulsar(tester, 'Mi perfil');
      expect(find.text('Ana'), findsOneWidget);
      await tester.enterText(_campo('Nombre visible'), 'Ana Sala');
      await _pulsar(tester, 'Guardar nombre');
      expect(cuenta.perfiles['ana'], 'Ana Sala');
      await _pulsar(tester, 'Cerrar sesión');
      expect(find.text(_ana.correo), findsNothing);
      expect(
        tester.widget<TextField>(_campo('Correo electrónico')).controller!.text,
        isEmpty,
      );
      await tester.enterText(_campo('Correo electrónico'), _luis.correo);
      await tester.enterText(_campo('Contraseña'), 'erronea');
      await _pulsar(tester, 'Entrar');
      expect(find.textContaining('son incorrectos'), findsOneWidget);
      expect(
        tester.widget<TextField>(_campo('Correo electrónico')).controller!.text,
        _luis.correo,
      );
      await tester.enterText(_campo('Contraseña'), 'clave-luis');
      await _pulsar(tester, 'Entrar');
      await tester.pumpAndSettle();
      expect(find.textContaining('ninguna temporada'), findsOneWidget);
      expect(find.text(_temporada.datos.nombre), findsNothing);
      await _pulsar(tester, 'Mi perfil');
      expect(find.text('Luis'), findsOneWidget);
      expect(find.text('Ana Sala'), findsNothing);
    },
  );

  testWidgets(
    'una sesión caducada durante el guardado obliga a identificarse',
    (tester) async {
      final cuenta = _CuentaMemoria(_ana)..denegarPerfil = true;
      await _montar(tester, cuenta);
      await _pulsar(tester, 'Mi perfil');
      await tester.enterText(_campo('Nombre visible'), 'Nuevo nombre');
      await _pulsar(tester, 'Guardar nombre');
      await tester.pumpAndSettle();
      expect(find.text('ENTRAR AL CLUB'), findsOneWidget);
      expect(find.textContaining('sesión ha caducado'), findsOneWidget);
      expect(find.text('Nuevo nombre'), findsNothing);
    },
  );

  testWidgets('un diálogo abierto se cierra si la sesión termina', (
    tester,
  ) async {
    final cuenta = _CuentaMemoria(_ana);
    await _montar(tester, cuenta);
    await _pulsar(tester, 'Mi perfil');
    await _pulsar(tester, 'Eliminar mi cuenta');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    cuenta.eventos.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('ENTRAR AL CLUB'), findsOneWidget);
  });

  testWidgets(
    'reintenta la carga y descarta la respuesta tardía de otra cuenta',
    (tester) async {
      final respuestaAntigua = Completer<List<Temporada>>();
      var intento = 0;
      final cuenta = _CuentaMemoria(_ana)
        ..consulta = (id) async {
          if (id == 'luis') return [];
          if (intento++ == 0) throw StateError('sin red');
          return respuestaAntigua.future;
        };
      await _montar(tester, cuenta);
      await _pulsar(tester, 'Reintentar');
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      cuenta.eventos.add(_luis);
      await tester.pumpAndSettle();
      respuestaAntigua.complete([_temporada]);
      await tester.pumpAndSettle();
      expect(find.textContaining('ninguna temporada'), findsOneWidget);
      expect(find.text(_temporada.datos.nombre), findsNothing);
    },
  );
  testWidgets('Reintentar recupera las temporadas de la cuenta actual', (
    tester,
  ) async {
    var intento = 0;
    final cuenta = _CuentaMemoria(_ana)
      ..consulta = (_) async {
        if (intento++ == 0) throw const ErrorCuenta('Sin conexión');
        return [_temporada];
      };
    await _montar(tester, cuenta);
    expect(find.text('Sin conexión'), findsOneWidget);
    await _pulsar(tester, 'Reintentar');
    await tester.pumpAndSettle();
    expect(find.text(_temporada.datos.nombre), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'cambiar de cuenta descarta el formulario y el calendario abiertos',
    (tester) async {
      final cuenta = _CuentaMemoria(_ana);
      await _montar(tester, cuenta);
      await _pulsar(tester, 'Nueva temporada');
      final nombre = _campo('Nombre de la temporada');
      await tester.ensureVisible(nombre);
      await tester.enterText(nombre, 'Borrador de Ana');
      final calendario = find.byTooltip('Elegir fecha de inicio');
      await tester.ensureVisible(calendario);
      await tester.tap(calendario);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      cuenta.eventos.add(_luis);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('Borrador de Ana'), findsNothing);
      expect(find.textContaining('ninguna temporada'), findsOneWidget);
      await _pulsar(tester, 'Nueva temporada');
      expect(tester.widget<TextField>(nombre).controller!.text, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Mis temporadas'), findsOneWidget);
    },
  );
}
