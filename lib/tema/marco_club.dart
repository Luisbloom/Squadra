import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/tema/tema_squadra.dart';

Duration duracionClub(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 260);

/// A partir de este ancho la app se organiza como en un portátil.
const anchoAmplio = 900.0;

/// Marca de Squadra: el pentágono central de un balón dentro de su contorno.
class MarcaSquadra extends StatelessWidget {
  const MarcaSquadra({
    super.key,
    this.tamano = 30,
    this.color = TemaSquadra.acento,
  });
  final double tamano;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(tamano), painter: _PintorMarca(color)),
  );
}

class _PintorMarca extends CustomPainter {
  const _PintorMarca(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final escala = size.width / 28;
    final centro = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      centro,
      12.5 * escala,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * escala,
    );
    final pentagono = Path();
    for (var i = 0; i < 5; i++) {
      final angulo = -pi / 2 + i * 2 * pi / 5;
      final punto = centro + Offset(cos(angulo), sin(angulo)) * 5.8 * escala;
      i == 0
          ? pentagono.moveTo(punto.dx, punto.dy)
          : pentagono.lineTo(punto.dx, punto.dy);
    }
    canvas.drawPath(pentagono..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PintorMarca anterior) => anterior.color != color;
}

/// Barra superior común: volver si hace falta, la marca, el nombre del club o
/// de la app y una acción a la derecha.
class BarraSquadra extends StatelessWidget {
  const BarraSquadra({
    super.key,
    this.nombre = 'SQUADRA',
    this.detalle,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
    this.accion,
    this.pestanas,
  });

  final String nombre;

  /// En pantallas anchas, las secciones en la misma barra (estilo FIFA): el
  /// detalle deja su sitio y la barra se oscurece.
  final Widget? pestanas;

  /// Texto tenue junto al nombre en pantallas anchas: temporada y cargo.
  final String? detalle;
  final VoidCallback? alVolver;
  final String etiquetaVolver;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final amplio = ancho >= anchoAmplio;
    final pestanas = amplio ? this.pestanas : null;
    final marca = Text(
      nombre.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: TemaSquadra.marcador,
        fontWeight: FontWeight.w600,
        fontSize: 28,
        height: 1,
        color: TemaSquadra.tinta,
      ),
    );
    if (pestanas != null) {
      return Container(
        height: 64,
        padding: EdgeInsets.only(left: alVolver == null ? 16 : 4, right: 12),
        decoration: const BoxDecoration(
          color: TemaSquadra.barraNoche,
          border: Border(bottom: BorderSide(color: TemaSquadra.regla)),
        ),
        child: Row(
          spacing: 10,
          children: [
            if (alVolver != null)
              IconButton(
                tooltip: etiquetaVolver,
                onPressed: alVolver,
                icon: const Icon(Icons.arrow_back),
              ),
            const MarcaSquadra(color: TemaSquadra.linea),
            // Con poco ancho, el escudo basta y las pestañas ganan el sitio.
            if (ancho >= 1280)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: marca,
              ),
            const VerticalDivider(width: 18, color: TemaSquadra.regla),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: pestanas,
              ),
            ),
            ?accion,
          ],
        ),
      );
    }
    return Container(
      height: 60,
      padding: EdgeInsets.only(left: alVolver == null ? 16 : 4, right: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TemaSquadra.regla)),
      ),
      child: Row(
        spacing: 10,
        children: [
          if (alVolver != null)
            IconButton(
              tooltip: etiquetaVolver,
              onPressed: alVolver,
              icon: const Icon(Icons.arrow_back),
            ),
          const MarcaSquadra(color: TemaSquadra.linea),
          // Nombre y detalle ocupan el hueco; la acción queda pegada a la derecha.
          Expanded(
            child: Row(
              spacing: 10,
              children: [
                Flexible(child: marca),
                if (detalle != null && amplio)
                  Flexible(
                    child: Text(
                      detalle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: TemaSquadra.tenue,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ?accion,
        ],
      ),
    );
  }
}

/// Título escrito a mano de una hoja y, debajo, una nota en su color.
class TituloHoja extends StatelessWidget {
  const TituloHoja(this.titulo, {super.key, this.nota, this.tamano = 28});
  final String titulo;
  final String? nota;
  final double tamano;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          titulo,
          style: TextStyle(
            fontFamily: TemaSquadra.mano,
            fontWeight: FontWeight.w700,
            fontSize: tamano,
            height: 1.15,
            color: TemaSquadra.tinta,
          ),
        ),
      ),
      if (nota != null)
        Text(
          nota!,
          style: TextStyle(
            fontFamily: TemaSquadra.mano,
            fontSize: 17,
            height: 1.3,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
    ],
  );
}

/// Marco común del acceso, la cuenta y los formularios: la barra arriba y una
/// hoja de la carpeta con la franja de [color]. En portátil, [lado] se
/// muestra a la izquierda de la carpeta (una vista previa, una carta).
class MarcoClub extends StatelessWidget {
  const MarcoClub({
    super.key,
    required this.titulo,
    required this.child,
    this.descripcion,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
    this.color = TemaSquadra.accion,
    this.lado,
    this.encima,
    this.panel = false,
    this.lateral = false,
    this.foto,
  });

  /// Foto de `recursos/imagenes` de fondo en la pantalla completa (no en
  /// ventana ni en panel).
  final String? foto;

  /// Con [panel]: en vez de ventana centrada, panel que entra por la derecha
  /// en portátil (y hoja que sube en móvil). Para abrirse con
  /// `abrirPanel(lateral: true)`.
  final bool lateral;

  /// Se dibuja como ventana emergente centrada, para abrirse con `abrirPanel`
  /// sobre la pantalla de la que viene.
  final bool panel;

  final String titulo;
  final String? descripcion;
  final Widget child;
  final VoidCallback? alVolver;
  final String etiquetaVolver;
  final Color color;
  final Widget? lado;

  /// Algo sobre la carpeta a todo el ancho, como unas pestañas.
  final Widget? encima;

  Widget _panel(BuildContext context, bool amplio) {
    final pantalla = MediaQuery.sizeOf(context);
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final conLado = lado != null && amplio;
    final hoja = HojaCuadriculada(
      color: color,
      relleno: const EdgeInsets.fromLTRB(20, 12, 12, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TituloHoja(titulo, nota: descripcion, tamano: 28),
                ),
              ),
              IconButton(
                tooltip: etiquetaVolver,
                onPressed: alVolver,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(0, 14, 8, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [?encima, child],
              ),
            ),
          ),
        ],
      ),
    );
    // Ventana emergente centrada: la pantalla de debajo se sigue viendo
    // oscurecida y la ventana crece con su contenido hasta un tope.
    return ColorSeccion(
      color: color,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            amplio ? 24 : 10,
            amplio ? 24 : 12,
            amplio ? 24 : 10,
            (amplio ? 24 : 12) + teclado,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: conLado ? 1000 : 560,
                maxHeight: max(320, pantalla.height - teclado - 48),
              ),
              child: Material(
                color: TemaSquadra.superficie,
                elevation: 24,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(18)),
                ),
                clipBehavior: Clip.antiAlias,
                child: conLado
                    ? IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: 340,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: lado,
                              ),
                            ),
                            Expanded(child: hoja),
                          ],
                        ),
                      )
                    : hoja,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lateral(BuildContext context, bool amplio) {
    final alto = MediaQuery.sizeOf(context).height;
    return ColorSeccion(
      color: color,
      child: Align(
        alignment: amplio ? Alignment.centerRight : Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SizedBox(
            width: amplio ? 480 : double.infinity,
            height: amplio ? alto : alto * .9,
            child: Material(
              color: TemaSquadra.superficie,
              elevation: 24,
              shape: amplio
                  ? const RoundedRectangleBorder()
                  : const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(18),
                      ),
                    ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                left: false,
                child: HojaCuadriculada(
                  color: color,
                  relleno: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: TituloHoja(
                                titulo,
                                nota: descripcion,
                                tamano: 28,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: etiquetaVolver,
                            onPressed: alVolver,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(0, 14, 8, 28),
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    if (panel && lateral) return _lateral(context, amplio);
    if (panel) return _panel(context, amplio);
    final hoja = CarpetaEntrenador(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TituloHoja(titulo, nota: descripcion, tamano: amplio ? 32 : 26),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
    return ColorSeccion(
      color: color,
      child: Scaffold(
        body: _conFoto(
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BarraSquadra(
                  alVolver: alVolver,
                  etiquetaVolver: etiquetaVolver,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      amplio ? 28 : 10,
                      amplio ? 28 : 14,
                      amplio ? 28 : 10,
                      32,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: lado != null && amplio ? 1040 : 620,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 14,
                          children: [
                            ?encima,
                            if (lado != null && amplio)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 28,
                                children: [
                                  SizedBox(width: 320, child: lado),
                                  Expanded(child: hoja),
                                ],
                              )
                            else
                              hoja,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// La foto de fondo, oscurecida para que la carpeta se lea encima.
  Widget _conFoto(Widget cuerpo) => foto == null
      ? cuerpo
      : Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              foto!,
              fit: BoxFit.cover,
              alignment: const Alignment(.4, 0),
              excludeFromSemantics: true,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xF014171C), Color(0xB314171C)],
                ),
              ),
            ),
            cuerpo,
          ],
        );
}

/// Etiqueta pequeña junto a un valor: cargo, estado o aviso.
class PastillaSquadra extends StatelessWidget {
  const PastillaSquadra(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: TemaSquadra.acentoSuave,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Text(
        texto,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: TemaSquadra.acentoTinta,
        ),
      ),
    ),
  );
}
