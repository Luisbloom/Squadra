import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/ficha_temporada.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _esperar(
  WidgetTester tester,
  Finder elemento, {
  bool visible = true,
}) async {
  final limite = DateTime.now().add(const Duration(seconds: 25));
  while ((elemento.evaluate().isNotEmpty != visible) &&
      DateTime.now().isBefore(limite)) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  expect(elemento, visible ? findsWidgets : findsNothing);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'la capitana cambia el entrenamiento y el jugador lo ve en su ficha',
    (tester) async {
      const url = String.fromEnvironment('SUPABASE_URL');
      const clavePublicable = String.fromEnvironment(
        'SUPABASE_PUBLISHABLE_KEY',
      );
      const temporada = String.fromEnvironment('AGENDA_TEMPORADA_ID');
      const correoCapitana = String.fromEnvironment('AGENDA_CORREO_CAPITANA');
      const claveCapitana = String.fromEnvironment('AGENDA_CLAVE_CAPITANA');
      const correoJugador = String.fromEnvironment('AGENDA_CORREO_JUGADOR');
      const claveJugador = String.fromEnvironment('AGENDA_CLAVE_JUGADOR');
      expect(
        [
          url,
          clavePublicable,
          temporada,
          correoCapitana,
          claveCapitana,
          correoJugador,
          claveJugador,
        ].every((valor) => valor.isNotEmpty),
        isTrue,
        reason: 'Configura dos cuentas de prueba y su temporada mediante --dart-define-from-file.',
      );

      final capitana = SupabaseClient(url, clavePublicable);
      final jugador = SupabaseClient(url, clavePublicable);
      // La web comparte la sesión de GoTrue por origen. Conservamos el token
      // de la capitana y cerramos su cliente antes del acceso del jugador.
      addTearDown(jugador.dispose);
      final editoraId = (await capitana.auth.signInWithPassword(
        email: correoCapitana,
        password: claveCapitana,
      )).user!.id;

      final datos = await TemporadasSupabase(cliente: capitana)
          .leer(editoraId, temporada);
      final escrituras = PostgrestClient(
        '$url/rest/v1',
        headers: {
          'apikey': clavePublicable,
          'Authorization':
              'Bearer ${capitana.auth.currentSession!.accessToken}',
        },
      );
      await capitana.dispose();
      addTearDown(escrituras.dispose);
      final lectorId = (await jugador.auth.signInWithPassword(
        email: correoJugador,
        password: claveJugador,
      )).user!.id;
      final temporadasJugador = TemporadasSupabase(cliente: jugador);
      expect(datos.cargo, 'capitan');
      expect(datos.archivada, false);
      expect(
        (await temporadasJugador.leer(lectorId, temporada)).cargo,
        'jugador',
      );

      final lectura = AgendaSupabase(cliente: jugador);
      final id = nuevoIdentificador();
      final titulo = 'Entrenamiento de prueba ${id.substring(0, 8)}';
      Future<void> guardar(
        String pabellon, {
        required bool editar,
        String? direccion,
      }) async {
        await escrituras.rpc(
          'guardar_actividad',
          params: {
            'p_temporada': temporada,
            'p_id': id,
            'p_editar': editar,
            'p_titulo': titulo,
            'p_fecha': diaDeTemporada(datos).toIso8601String().split('T').first,
            'p_hora_inicio': '18:30',
            'p_categoria': 'entrenamiento',
            'p_pabellon': pabellon,
            'p_hora_fin': null,
            'p_direccion': direccion,
            'p_hora_convocatoria': null,
            'p_notas': null,
            'p_notas_equipamiento': null,
          },
        );
      }

      Future<void> eliminar() async {
        await escrituras.rpc(
          'eliminar_actividad',
          params: {'p_temporada': temporada, 'p_id': id},
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: FichaTemporada(
            usuarioId: lectorId,
            temporadaId: temporada,
            servicio: temporadasJugador,
            servicioAgenda: lectura,
            servicioGastos: GastosSupabase(cliente: jugador),
            servicioEquipo: EquipoSupabase(cliente: jugador),
            servicioSecciones: SeccionesSupabase(cliente: jugador),
            alCaducar: () => fail('La sesión del jugador ha caducado.'),
          ),
        ),
      );
      Finder pestana(String nombre) =>
          find.textContaining(RegExp('^$nombre\$', caseSensitive: false));
      final agenda = pestana('Agenda');
      await _esperar(tester, agenda);
      await tester.tap(agenda.first);
      await _esperar(tester, find.text('Todas las categorías'));
      var creada = false;
      try {
        await guardar('Pista A · $id', editar: false);
        creada = true;
        await _esperar(tester, find.textContaining('Pista A · $id'));
        expect(find.byTooltip('Acciones de $titulo'), findsNothing);
        await guardar(
          'Pista B · $id',
          editar: true,
          direccion: 'Calle Río, 2 · $id',
        );
        await _esperar(tester, find.textContaining('Pista B · $id'));
        expect(find.text('Calle Río, 2 · $id'), findsOneWidget);
        final tarjeta = find
            .ancestor(of: find.text(titulo), matching: find.byType(Card))
            .first;
        expect(
          find.descendant(of: tarjeta, matching: find.text('Cómo llegar')),
          findsOneWidget,
        );
        expect(find.textContaining('Pista A · $id'), findsNothing);

        final gastos = pestana('Gastos');
        await tester.ensureVisible(gastos.first);
        await tester.tap(gastos.first);
        await _esperar(
          tester,
          find.text('Todas las categorías'),
          visible: false,
        );
        await guardar('Pista C · $id', editar: true);
        await tester.ensureVisible(agenda.first);
        await tester.tap(agenda.first);
        await _esperar(tester, find.textContaining('Pista C · $id'));

        await eliminar();
        creada = false;
        await _esperar(tester, find.text(titulo), visible: false);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        if (creada) await eliminar();
      }
    },
  );
}
