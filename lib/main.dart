import 'package:squadra/comun/ubicacion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:squadra/configuracion/pantalla_arranque.dart';
import 'package:squadra/configuracion/servicio_arranque.dart';
import 'package:squadra/cuenta/avisos_push.dart';
import 'package:squadra/cuenta/puerta_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Direcciones limpias (/temporada/…) en vez de /#/temporada/….
  usePathUrlStrategy();
  UbicacionWeb.iniciar();
  mostrarAvisosConLaAppAbierta();
  runApp(const Squadra());
}

class Squadra extends StatelessWidget {
  const Squadra({
    super.key,
    this.inicializar = inicializarSupabase,
    this.destino = const PuertaCuenta(),
  });

  final Future<void> Function() inicializar;
  final Widget destino;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Squadra',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: mensajesDeLaApp,
    locale: const Locale('es', 'ES'),
    supportedLocales: const [Locale('es', 'ES')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: TemaSquadra.tema,
    // La URL de la web guarda la temporada abierta (`UbicacionWeb`), no una
    // ruta de este navegador: se arranca siempre por la pantalla de arranque.
    onGenerateInitialRoutes: (_) => [_arranque()],
    onGenerateRoute: (_) => _arranque(),
  );

  Route<void> _arranque() => MaterialPageRoute<void>(
    builder: (_) =>
        PantallaArranque(inicializar: inicializar, destino: destino),
  );
}
