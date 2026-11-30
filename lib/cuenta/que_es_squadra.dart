import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Qué es Squadra, junto al acceso: para quien abre la web sin conocerla.
/// En portátil llena el panel de la izquierda; en móvil, [plegable] encima
/// del formulario.
class QueEsSquadra extends StatelessWidget {
  const QueEsSquadra({super.key, this.plegable = false});
  final bool plegable;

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

  static Widget _invitacion({required bool compacta}) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: compacta ? 14 : 18,
      vertical: compacta ? 12 : 16,
    ),
    decoration: BoxDecoration(
      color: const Color(0xff1e1b10),
      borderRadius: BorderRadius.circular(compacta ? 12 : 14),
      border: Border.all(color: const Color(0xff5a4e26)),
    ),
    child: Row(
      spacing: 14,
      children: [
        if (!compacta)
          const Icon(Icons.redeem_outlined, color: TemaSquadra.acento),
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
              fontSize: compacta ? 14 : 15,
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

  Widget _panel() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 36,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Semantics(
              header: true,
              child: Text.rich(
                const TextSpan(
                  text: 'LA TEMPORADA DE TU CLUB, ',
                  children: [
                    TextSpan(
                      text: 'EN UN SOLO SITIO',
                      style: TextStyle(color: TemaSquadra.acento),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontFamily: TemaSquadra.titular,
                  fontSize: 54,
                  height: 1.02,
                  letterSpacing: .5,
                  color: TemaSquadra.tinta,
                ),
              ),
            ),
            const Text(
              _resumen,
              style: TextStyle(
                fontSize: 19,
                height: 1.5,
                color: TemaSquadra.tenue,
              ),
            ),
          ],
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: LayoutBuilder(
          builder: (context, limites) {
            final columnas = limites.maxWidth >= 480 ? 2 : 1;
            final ancho = (limites.maxWidth - 14 * (columnas - 1)) / columnas;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final (icono, color, titulo, texto) in _secciones)
                  Container(
                    width: ancho,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: TemaSquadra.superficie,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: TemaSquadra.borde),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: [
                        _icono(icono, color, 40),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                titulo,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: TemaSquadra.tinta,
                                ),
                              ),
                              Text(
                                texto,
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.4,
                                  color: TemaSquadra.tenue,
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
          },
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: _invitacion(compacta: false),
      ),
    ],
  );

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
