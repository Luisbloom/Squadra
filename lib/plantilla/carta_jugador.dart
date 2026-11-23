import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/tema_squadra.dart';

enum NivelCarta { oro, plata, bronce }

/// Oro si debe recibir, plata si está al día y bronce si debe aportar.
NivelCarta nivelCarta(int saldo) => saldo > 0
    ? NivelCarta.oro
    : saldo < 0
    ? NivelCarta.bronce
    : NivelCarta.plata;

/// La «media» de la carta: el saldo en euros enteros, con signo.
String mediaCarta(int saldo) {
  final euros = saldo.abs() ~/ 100;
  if (saldo > 0) return '+$euros';
  if (saldo < 0 && euros > 0) return '−$euros';
  return '0';
}

class DatosCarta {
  const DatosCarta({
    required this.nombre,
    required this.posicion,
    required this.saldo,
    required this.pagado,
    required this.asignado,
    required this.gastosPagados,
    required this.repartos,
    this.dorsal,
  });

  final String nombre;

  /// Abreviatura de tres letras: POR, CIE, ALA, PIV o el cargo (ENT, RES…).
  final String posicion;
  final int? dorsal;

  /// Céntimos.
  final int saldo, pagado, asignado;
  final int gastosPagados, repartos;
}

/// Carta de jugador al estilo de los cromos de fútbol. Se dibuja siempre a
/// 150 × 212 y se escala entera, así ninguna pieza se descuadra.
class CartaJugador extends StatelessWidget {
  const CartaJugador(this.datos, {super.key, this.ancho = 150});

  final DatosCarta datos;
  final double ancho;

  static const _base = Size(150, 212);

  @override
  Widget build(BuildContext context) {
    final nivel = nivelCarta(datos.saldo);
    final (claro, medio, oscuro, tinta) = switch (nivel) {
      NivelCarta.oro => (
        const Color(0xFFFFF1B8),
        const Color(0xFFE8C25A),
        const Color(0xFFB98A2C),
        const Color(0xFF3B2A06),
      ),
      NivelCarta.plata => (
        const Color(0xFFFFFFFF),
        const Color(0xFFCFD5DD),
        const Color(0xFF8F98A5),
        const Color(0xFF22262C),
      ),
      NivelCarta.bronce => (
        const Color(0xFFF6C9A0),
        const Color(0xFFC98A52),
        const Color(0xFF8A5326),
        const Color(0xFF2E1605),
      ),
    };
    final estado = estadoSaldo(datos.saldo).toLowerCase();
    return Semantics(
      label:
          '${datos.nombre}, ${datos.posicion}'
          '${datos.dorsal == null ? '' : ', dorsal ${datos.dorsal}'}: '
          '$estado ${euros(datos.saldo.abs())}',
      excludeSemantics: true,
      child: SizedBox(
        width: ancho,
        height: ancho * _base.height / _base.width,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: _base,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Color(0x73000000),
                    blurRadius: 18,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: ClipPath(
                clipper: const _Escudo(),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [claro, medio, oscuro, medio],
                      stops: const [0, .3, .7, 1],
                    ),
                  ),
                  child: DefaultTextStyle(
                    style: TextStyle(
                      color: tinta,
                      fontFamily: TemaSquadra.marcador,
                      fontWeight: FontWeight.w600,
                      height: 1,
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 10,
                          top: 16,
                          width: 48,
                          child: Column(
                            children: [
                              FittedBox(
                                child: Text(
                                  mediaCarta(datos.saldo),
                                  style: const TextStyle(fontSize: 28),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                datos.posicion,
                                style: const TextStyle(fontSize: 16),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                width: 20,
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: tinta, width: 1.5),
                                ),
                                child: const Text(
                                  'SQ',
                                  style: TextStyle(fontSize: 10),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          right: 10,
                          top: 12,
                          width: 82,
                          height: 82,
                          child: CustomPaint(
                            painter: _Silueta(
                              camiseta: Color.lerp(oscuro, tinta, .45)!,
                              dorsal: datos.dorsal,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          top: 98,
                          height: 27,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.symmetric(
                                horizontal: BorderSide(
                                  color: tinta.withValues(alpha: .25),
                                ),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                datos.nombre.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 22),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          top: 131,
                          child: _Estadisticas(datos, tinta),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Estadisticas extends StatelessWidget {
  const _Estadisticas(this.datos, this.tinta);
  final DatosCarta datos;
  final Color tinta;

  @override
  Widget build(BuildContext context) {
    String e(int centimos) => '${centimos.abs() ~/ 100}';
    final pares = [
      (e(datos.pagado), 'PAG'),
      ('${datos.gastosPagados}', 'GAS'),
      (e(datos.asignado), 'COR'),
      ('${datos.repartos}', 'REP'),
      (mediaCarta(datos.saldo), 'SAL'),
      (datos.dorsal?.toString() ?? '—', 'DOR'),
    ];
    return Column(
      children: [
        for (var fila = 0; fila < 3; fila++)
          SizedBox(
            height: 18,
            child: Row(
              children: [
                for (final (valor, etiqueta) in pares.sublist(
                  fila * 2,
                  fila * 2 + 2,
                ))
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            valor,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: const TextStyle(fontSize: 17),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          etiqueta,
                          style: TextStyle(
                            fontFamily: 'Barlow',
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                            color: tinta.withValues(alpha: .8),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Escudo con las esquinas superiores recortadas y la punta baja poco marcada.
class _Escudo extends CustomClipper<Path> {
  const _Escudo();

  @override
  Path getClip(Size t) => Path()
    ..moveTo(t.width * .14, 0)
    ..lineTo(t.width * .86, 0)
    ..lineTo(t.width, t.height * .07)
    ..lineTo(t.width, t.height * .9)
    ..lineTo(t.width / 2, t.height)
    ..lineTo(0, t.height * .9)
    ..lineTo(0, t.height * .07)
    ..close();

  @override
  bool shouldReclip(_Escudo anterior) => false;
}

/// Busto con camiseta y dorsal, mientras no haya fotos de perfil.
class _Silueta extends CustomPainter {
  const _Silueta({required this.camiseta, required this.dorsal});
  final Color camiseta;
  final int? dorsal;

  @override
  void paint(Canvas canvas, Size t) {
    final w = t.width;
    canvas.drawCircle(
      Offset(w / 2, w * .32),
      w * .17,
      Paint()..color = const Color(0x2EFFFFFF),
    );
    final cuerpo = Path()
      ..moveTo(w * .14, w)
      ..cubicTo(w * .14, w * .68, w * .3, w * .57, w * .5, w * .57)
      ..cubicTo(w * .7, w * .57, w * .86, w * .68, w * .86, w)
      ..close();
    canvas.drawPath(cuerpo, Paint()..color = camiseta);
    canvas.drawPath(
      Path()
        ..moveTo(w * .4, w * .59)
        ..lineTo(w * .5, w * .7)
        ..lineTo(w * .6, w * .59),
      Paint()
        ..color = const Color(0x59000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    if (dorsal case final numero?) {
      final texto = TextPainter(
        text: TextSpan(
          text: '$numero',
          style: TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: w * .26,
            color: const Color(0x73000000),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      texto.paint(
        canvas,
        Offset((w - texto.width) / 2, w - texto.height * .92),
      );
    }
  }

  @override
  bool shouldRepaint(_Silueta anterior) =>
      anterior.camiseta != camiseta || anterior.dorsal != dorsal;
}

/// Tres letras para la carta: la posición en la pista o, si no la tiene, el cargo.
String abreviaturaPosicion(String? posicion, String cargo) =>
    switch (posicion) {
      'portero' => 'POR',
      'cierre' => 'CIE',
      'ala' => 'ALA',
      'pivot' => 'PIV',
      _ => switch (cargo) {
        'responsable' => 'RES',
        'entrenador' => 'ENT',
        'capitan' => 'CAP',
        _ => 'JUG',
      },
    };

/// Las cartas de todos los miembros, ordenadas de quien más debe recibir a
/// quien más debe aportar.
List<(MiembroEquipo, DatosCarta)> cartasDelEquipo(
  List<Gasto> gastos,
  List<MiembroEquipo> miembros,
) {
  final porId = {for (final m in miembros) m.usuarioId: m};
  return [
    for (final s in calcularBalance(gastos, porId.keys))
      if (porId[s.usuarioId] case final m?)
        (
          m,
          DatosCarta(
            nombre: m.nombre,
            posicion: abreviaturaPosicion(m.posicion, m.cargo),
            dorsal: m.dorsal,
            saldo: s.saldo,
            pagado: s.pagado,
            asignado: s.asignado,
            gastosPagados: gastos
                .where((g) => g.pagadorId == m.usuarioId)
                .length,
            repartos: gastos
                .where((g) => g.partes.any((p) => p.usuarioId == m.usuarioId))
                .length,
          ),
        ),
  ];
}
