import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/temporadas/portada_temporada.dart';

void main() {
  testWidgets(
    'el club y la carta muestran su imagen y el rival sus iniciales',
    (tester) async {
      final archivo = await rootBundle.load(
        'recursos/imagenes/marca-squadra.png',
      );
      final imagen = archivo.buffer.asUint8List(
        archivo.offsetInBytes,
        archivo.lengthInBytes,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                EscudoEquipo(
                  texto: 'SQ',
                  fondo: Colors.blue,
                  tinta: Colors.white,
                  imagen: imagen,
                ),
                const EscudoEquipo(
                  texto: 'RV',
                  fondo: Colors.white,
                  tinta: Colors.black,
                ),
                CartaJugador(
                  DatosCarta(nombre: 'Ana', posicion: 'ALA', escudo: imagen),
                ),
              ],
            ),
          ),
        ),
      );
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
        findsNWidgets(2),
      );
      expect(find.text('RV'), findsOneWidget);
      expect(find.text('SQ'), findsNothing);
    },
  );
}
