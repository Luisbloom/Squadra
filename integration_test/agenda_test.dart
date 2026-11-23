import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/comun/identificador.dart';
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
  expect(elemento, visible ? findsOneWidget : findsNothing);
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
      addTearDown(capitana.dispose);
      addTearDown(jugador.dispose);
      final editoraId = (await capitana.auth.signInWithPassword(
        email: correoCapitana,
        password: claveCapitana,
      )).user!.id;
      final lectorId = (await jugador.auth.signInWithPassword(
        email: correoJugador,
        password: claveJugador,
      )).user!.id;
      final datos = await TemporadasSupabase(cliente: capitana)
          .leer(editoraId, temporada);
      final temporadasJugador = TemporadasSupabase(cliente: jugador);
      expect(datos.cargo, 'capitan');
      expect(datos.archivada, false);
      expect(
        (await temporadasJugador.leer(lectorId, temporada)).cargo,
        'jugador',
      );
      final escritura = AgendaSupabase(cliente: capitana);
      final lectura = AgendaSupabase(cliente: jugador);
      final id = nuevoIdentificador();
      final titulo = 'Entrenamiento de prueba ${id.substring(0, 8)}';
      Actividad entrenamiento(String pabellon) => Actividad(
        id: id,
        titulo: titulo,
        autorId: editoraId,
        fecha: diaDeTemporada(datos),
        inicio: '18:30',
        categoria: CategoriaActividad.entrenamiento,
        pabellon: pabellon,
      );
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
            servicioSecciones: SeccionesSupabase(cliente: jugador),
            alCaducar: () => fail('La sesión del jugador ha caducado.'),
          ),
        ),
      );
      await _esperar(tester, find.text('Todas las categorías'));
      var creada = false;
      try {
        await escritura.guardar(
          editoraId,
          temporada,
          entrenamiento('Pista A · $id'),
          editar: false,
        );
        creada = true;
        await _esperar(tester, find.text('Pista A · $id'));
        expect(find.byTooltip('Acciones de $titulo'), findsNothing);
        await escritura.guardar(
          editoraId,
          temporada,
          entrenamiento('Pista B · $id'),
          editar: true,
        );
        await _esperar(tester, find.text('Pista B · $id'));
        expect(find.text('Pista A · $id'), findsNothing);

        final gastos = find.widgetWithText(ChoiceChip, 'Gastos');
        await tester.ensureVisible(gastos);
        await tester.tap(gastos);
        await _esperar(
          tester,
          find.text('Todas las categorías'),
          visible: false,
        );
        await escritura.guardar(
          editoraId,
          temporada,
          entrenamiento('Pista C · $id'),
          editar: true,
        );
        final agenda = find.widgetWithText(ChoiceChip, 'Agenda');
        await tester.ensureVisible(agenda);
        await tester.tap(agenda);
        await _esperar(tester, find.text('Pista C · $id'));

        await escritura.eliminar(editoraId, temporada, id);
        creada = false;
        await _esperar(tester, find.text(titulo), visible: false);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        if (creada) await escritura.eliminar(editoraId, temporada, id);
      }
    },
  );
}
