import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Qué es Squadra, junto al acceso: para quien abre la web sin conocerla.
/// En portátil llena el panel de la izquierda; en móvil, [plegable] encima
/// del formulario.
class QueEsSquadra extends StatelessWidget {
  const QueEsSquadra({super.key, this.plegable = false, this.escala = 1});
  final bool plegable;

  /// Tamaño del panel respecto a su diseño de 640 px: en pantallas grandes
  /// crece para no dejar un hueco vacío junto al formulario.
  final double escala;

  static const _secciones = [
    (
      Icons.calendar_month_outlined,
      TemaSquadra.colorAgenda,
      'Agenda y convocatorias',
      'Rival, hora y pabellón. Confirmas si vas con un toque.',
    ),
    (
      Icons.groups_outlined,
      TemaSquadra.colorPlantilla,
      'Plantilla y alineación',
      'Cartas de jugador, quinteto en pista y banquillo.',
    ),
    (
      Icons.credit_card,
      TemaSquadra.colorBalance,
      'Tesorería clara',
      'Cuotas con tarjeta y gastos repartidos sin hojas de cálculo.',
    ),
    (
      Icons.folder_outlined,
      TemaSquadra.colorDocumentos,
      'Documentos del equipo',
      'Fichas, seguros y normativa, solo para los miembros.',
    ),
  ];

  static const _resumen =
      'Partidos, plantilla, cuotas y papeles del equipo. Cuando alguien '
      'cambia algo, el resto lo ve al momento.';

  static Widget _icono(IconData icono, Color color, double lado) => Container(
    width: lado,
    height: lado,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .17),
      borderRadius: BorderRadius.circular(lado / 4),
    ),
    // Un tono más claro del color de la sección para que destaque en oscuro.
    child: Icon(
      icono,
      size: lado * .55,
      color: Color.lerp(color, Colors.white, .25),
    ),
  );

  static Widget _invitacion({required bool compacta, double escala = 1}) =>
      Container(
        padding: EdgeInsets.symmetric(
          horizontal: (compacta ? 14 : 18) * escala,
          vertical: (compacta ? 12 : 16) * escala,
        ),
        decoration: BoxDecoration(
          color: const Color(0xff1e1b10),
          borderRadius: BorderRadius.circular((compacta ? 12 : 14) * escala),
          border: Border.all(color: const Color(0xff5a4e26)),
        ),
        child: Row(
          spacing: 14 * escala,
          children: [
            if (!compacta)
              Icon(
                Icons.redeem_outlined,
                size: 24 * escala,
                color: TemaSquadra.acento,
              ),
            Expanded(
              child: Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(
                      text: '¿Te han invitado? ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text:
                          'Crea tu cuenta y después escribe el código que te '
                          'pasó tu equipo.',
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: (compacta ? 14 : 15) * escala,
                  height: 1.45,
                  color: TemaSquadra.acentoTinta,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => plegable ? _plegable() : _panel();

  Widget _tarjeta((IconData, Color, String, String) s) {
    final (icono, color, titulo, texto) = s;
    final e = escala;
    return Container(
      padding: EdgeInsets.all(16 * e),
      decoration: BoxDecoration(
        color: TemaSquadra.superficie,
        borderRadius: BorderRadius.circular(14 * e),
        border: Border.all(color: TemaSquadra.borde),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14 * e,
        children: [
          _icono(icono, color, 40 * e),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4 * e,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 17 * e,
                    fontWeight: FontWeight.w700,
                    color: TemaSquadra.tinta,
                  ),
                ),
                Text(
                  texto,
                  style: TextStyle(
                    fontSize: 15 * e,
                    height: 1.4,
                    color: TemaSquadra.tenue,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Sin LayoutBuilder: el panel se centra en vertical con IntrinsicHeight.
  Widget _panel() {
    final e = escala;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 640 * e),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 36 * e,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16 * e,
            children: [
              Semantics(
                header: true,
                child: Text.rich(
                  const TextSpan(
                    text: 'LA TEMPORADA DE TU CLUB,\n',
                    children: [
                      TextSpan(
                        text: 'EN UN SOLO SITIO',
                        style: TextStyle(color: TemaSquadra.acento),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    fontFamily: TemaSquadra.titular,
                    fontSize: 54 * e,
                    height: 1.02,
                    letterSpacing: .5,
                    color: TemaSquadra.tinta,
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 560 * e),
                child: Text(
                  _resumen,
                  style: TextStyle(
                    fontSize: 19 * e,
                    height: 1.5,
                    color: TemaSquadra.tenue,
                  ),
                ),
              ),
            ],
          ),
          Column(
            spacing: 14 * e,
            children: [
              for (var i = 0; i < _secciones.length; i += 2)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14 * e,
                    children: [
                      Expanded(child: _tarjeta(_secciones[i])),
                      Expanded(child: _tarjeta(_secciones[i + 1])),
                    ],
                  ),
                ),
            ],
          ),
          _invitacion(compacta: false, escala: e),
        ],
      ),
    );
  }

  Widget _plegable() => Material(
    color: TemaSquadra.superficie,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: TemaSquadra.borde),
    ),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      initiallyExpanded: true,
      title: const Text(
        '¿Qué es Squadra?',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      subtitle: const Text(
        'La temporada de tu club, en un solo sitio.',
        style: TextStyle(fontSize: 14, color: TemaSquadra.tenue),
      ),
      iconColor: TemaSquadra.acento,
      collapsedIconColor: TemaSquadra.acento,
      shape: const Border(),
      collapsedShape: const Border(),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const Text(
              _resumen,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: TemaSquadra.tenue,
              ),
            ),
            for (final (icono, color, titulo, _) in _secciones)
              Row(
                spacing: 12,
                children: [
                  _icono(icono, color, 34),
                  Expanded(
                    child: Text(
                      titulo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: TemaSquadra.tinta,
                      ),
                    ),
                  ),
                ],
              ),
            _invitacion(compacta: true),
          ],
        ),
      ],
    ),
  );
}
