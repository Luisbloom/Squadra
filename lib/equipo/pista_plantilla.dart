import 'dart:math';

import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:flutter/material.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Dónde va el centro de cada carta, como fracción del espacio en el que cabe
/// entera dentro de las líneas (0 = pegada a una banda o a un fondo, 1 = a la
/// otra): el 1-2-1 del fútbol sala, con el pívot arriba, las alas abiertas,
/// el cierre detrás y el portero en su área.
const _huecos = {
  'pivot': [Offset(.5, 0)],
  'ala': [Offset(.08, .36), Offset(.92, .36)],
  'cierre': [Offset(.5, .65)],
  'portero': [Offset(.5, 1)],
};

/// Reglas de juego del Futsal (FIFA 2024/25, regla 3): cinco en pista, uno de
/// ellos guardameta, y hasta nueve suplentes en competición oficial.
const jugadoresEnPista = 5;
const maximoEnActa = 14;

/// Margen de las líneas de la pista.
const _margenPista = 10.0;

/// Las cartas en el orden en que cada uno entró en el equipo ([miembros] ya
/// viene así): la titularidad no depende del saldo.
List<(MiembroEquipo, DatosCarta)> porOrdenDeAlta(
  List<(MiembroEquipo, DatosCarta)> cartas,
  List<MiembroEquipo> miembros,
) {
  final orden = {for (final (i, m) in miembros.indexed) m.usuarioId: i};
  return [...cartas]
    ..sort((a, b) => orden[a.$1.usuarioId]!.compareTo(orden[b.$1.usuarioId]!));
}

List<(MiembroEquipo, DatosCarta)> cartasDelPartido(
  List<(MiembroEquipo, DatosCarta)> cartas,
  Actividad partido,
) => [
  for (final (miembro, carta) in cartas)
    if (partido.convocados.contains(miembro.usuarioId))
      (
        (
          usuarioId: miembro.usuarioId,
          nombre: miembro.nombre,
          fotoRevision: miembro.fotoRevision,
          cargo: miembro.cargo,
          posicion: miembro.posicion,
          dorsal: miembro.dorsal,
          puesto: partido.titulares[miembro.usuarioId],
          eliminado: miembro.eliminado,
        ),
        carta,
      ),
];

/// Reparte la plantilla entre la pista y el banquillo según el puesto guardado
/// de cada uno (la alineación); sin puesto, o si no cabe, al banquillo. El
/// cuerpo técnico nunca sale a la pista. [libres] son los puestos que nadie
/// ocupa, para dibujarlos vacíos.
({
  List<(MiembroEquipo, DatosCarta, Offset)> pista,
  List<(MiembroEquipo, DatosCarta)> banquillo,
  List<(String, Offset)> libres,
})
alinear(List<(MiembroEquipo, DatosCarta)> cartas) {
  final libres = {
    for (final e in _huecos.entries) e.key: [...e.value],
  };
  final pista = <(MiembroEquipo, DatosCarta, Offset)>[];
  final banquillo = <(MiembroEquipo, DatosCarta)>[];
  for (final (m, carta) in cartas) {
    final hueco = m.cargo == 'entrenador' ? null : libres[m.puesto];
    if (hueco != null && hueco.isNotEmpty) {
      pista.add((m, carta, hueco.removeAt(0)));
    } else {
      banquillo.add((m, carta));
    }
  }
  return (
    pista: pista,
    banquillo: banquillo,
    libres: [
      for (final e in libres.entries)
        for (final sitio in e.value) (e.key, sitio),
    ],
  );
}

/// El quinteto colocado sobre una pista de fútbol sala.
class PistaPlantilla extends StatelessWidget {
  const PistaPlantilla({
    super.key,
    required this.pista,
    required this.puedeEditar,
    required this.alPulsar,
    this.libres = const [],
    this.alPulsarHueco,
    this.alSoltar,
  });

  final List<(MiembroEquipo, DatosCarta, Offset)> pista;

  /// Puestos sin jugador: se ven como un hueco con su posición.
  final List<(String, Offset)> libres;
  final bool Function(MiembroEquipo) puedeEditar;

  /// Abre las opciones del miembro (cambios, ficha).
  final ValueChanged<MiembroEquipo> alPulsar;

  /// Elegir quién ocupa un puesto libre. `null` si no se puede cambiar.
  final ValueChanged<String>? alPulsarHueco;

  /// Una carta arrastrada cae en [puesto], sobre [sobre] si estaba ocupado.
  /// `null` si no se puede cambiar la alineación (y entonces no se arrastra).
  final void Function(MiembroEquipo entra, String puesto, MiembroEquipo? sobre)?
  alSoltar;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      // Una pista de fútbol sala mide el doble de larga que de ancha; aquí,
      // 1,5 veces para que quepa en pantalla sin achatarse en el portátil.
      // En el portátil la pista entera cabe en la ventana, sin desplazarse:
      // le quita al alto lo que ocupan la barra y la cabecera de la hoja.
      final pantalla = MediaQuery.sizeOf(context);
      final tope = pantalla.width >= anchoAmplio
          ? max(420.0, pantalla.height - 350)
          : 640.0;
      final alto = min(limites.maxWidth * 1.5, min(640.0, tope));
      final ancho = alto / 1.5;
      final carta = min(104.0, ancho * .24);
      final altoCarta = carta * 212 / 150;
      // Cada carta cabe entera dentro de las líneas.
      final libreX = ancho - 2 * _margenPista - carta;
      final libreY = alto - 2 * _margenPista - altoCarta;
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: ancho,
            height: alto,
            child: CustomPaint(
              painter: const _Pista(),
              child: Stack(
                children: [
                  for (final (posicion, sitio) in libres)
                    Positioned(
                      left: _margenPista + sitio.dx * libreX,
                      top: _margenPista + sitio.dy * libreY,
                      child: HuecoVacio(
                        abreviatura: abreviaturaPosicion(posicion, 'jugador'),
                        ancho: carta,
                        alPulsar: alPulsarHueco == null
                            ? null
                            : () => alPulsarHueco!(posicion),
                        alRecibir: alSoltar == null
                            ? null
                            : (entra) => alSoltar!(entra, posicion, null),
                      ),
                    ),
                  for (final (m, datos, sitio) in pista)
                    Positioned(
                      left: _margenPista + sitio.dx * libreX,
                      top: _margenPista + sitio.dy * libreY,
                      child: CartaArrastrable(
                        miembro: m,
                        datos: datos,
                        ancho: carta,
                        alPulsar: puedeEditar(m) ? () => alPulsar(m) : null,
                        arrastrable: alSoltar != null,
                        alRecibir: alSoltar == null || m.puesto == null
                            ? null
                            : (entra) => alSoltar!(entra, m.puesto!, m),
                        aviso: fueraDePosicion(m),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Un puesto sin jugador, del tamaño de una carta: su posición y «Libre».
class HuecoVacio extends StatelessWidget {
  const HuecoVacio({
    super.key,
    required this.abreviatura,
    required this.ancho,
    this.alPulsar,
    this.alRecibir,
  });
  final String abreviatura;
  final double ancho;

  /// Elegir quién lo ocupa.
  final VoidCallback? alPulsar;

  /// Una carta soltada encima.
  final ValueChanged<MiembroEquipo>? alRecibir;

  @override
  Widget build(BuildContext context) {
    Widget hueco = _dibujo();
    if (alPulsar case final pulsar?) {
      hueco = Tooltip(
        message: 'Elegir quién juega de $abreviatura',
        child: Semantics(
          button: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(onTap: pulsar, child: hueco),
          ),
        ),
      );
    }
    if (alRecibir case final recibir?) {
      // Copia fija: el builder no puede leer `hueco`, que pasa a ser el propio
      // DragTarget y lo metería dentro de sí mismo sin fin.
      final dentro = hueco;
      hueco = DragTarget<MiembroEquipo>(
        onAcceptWithDetails: (d) => recibir(d.data),
        builder: (_, candidatos, _) => _Resaltado(
          activo: candidatos.isNotEmpty,
          ancho: ancho,
          child: dentro,
        ),
      );
    }
    return hueco;
  }

  Widget _dibujo() => Semantics(
    label: 'Puesto libre: $abreviatura',
    excludeSemantics: true,
    child: Container(
      width: ancho,
      height: ancho * 212 / 150,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x1A8B6CF0),
        borderRadius: BorderRadius.circular(ancho * .1),
        border: Border.all(color: const Color(0x668B6CF0), width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Text(
              abreviatura,
              style: TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: ancho * .3,
                height: 1,
                color: TemaSquadra.colorPlantilla,
              ),
            ),
            Text(
              'LIBRE',
              style: TextStyle(
                fontSize: max(9, ancho * .11),
                fontWeight: FontWeight.w700,
                letterSpacing: .8,
                color: TemaSquadra.tenue,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Brillo dorado alrededor de una carta o hueco mientras se le acerca otra.
class _Resaltado extends StatelessWidget {
  const _Resaltado({
    required this.activo,
    required this.ancho,
    required this.child,
  });
  final bool activo;
  final double ancho;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 120),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(ancho * .12),
      boxShadow: activo
          ? const [BoxShadow(color: Color(0xCCE8C25A), blurRadius: 14)]
          : const [],
    ),
    child: AnimatedScale(
      scale: activo ? 1.06 : 1,
      duration: const Duration(milliseconds: 120),
      child: child,
    ),
  );
}

/// «Juega de CIE» si su puesto en la pista no es su posición natural.
String? fueraDePosicion(MiembroEquipo m) =>
    m.puesto != null && m.posicion != null && m.puesto != m.posicion
    ? 'Juega de ${abreviaturaPosicion(m.puesto, 'jugador')}'
    : null;

/// Carta de la plantilla que se puede pulsar, arrastrar (para hacer un cambio)
/// y recibir otra carta encima.
class CartaArrastrable extends StatelessWidget {
  const CartaArrastrable({
    super.key,
    required this.miembro,
    required this.datos,
    required this.ancho,
    this.alPulsar,
    this.arrastrable = false,
    this.alRecibir,
    this.aviso,
  });

  final MiembroEquipo miembro;
  final DatosCarta datos;
  final double ancho;
  final VoidCallback? alPulsar;
  final bool arrastrable;
  final ValueChanged<MiembroEquipo>? alRecibir;

  /// Una nota sobre la carta, como «Juega de CIE».
  final String? aviso;

  @override
  Widget build(BuildContext context) {
    Widget carta = CartaPulsable(
      datos: datos,
      ancho: ancho,
      etiqueta: miembro.nombre,
      mensaje: 'Opciones de ${miembro.nombre}',
      alPulsar: alPulsar,
    );
    if (aviso case final nota?) {
      carta = Stack(
        children: [
          carta,
          Positioned(
            left: 0,
            right: 0,
            bottom: ancho * .06,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xE6E8743B),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  nota,
                  style: TextStyle(
                    fontSize: max(9, ancho * .09),
                    fontWeight: FontWeight.w800,
                    color: TemaSquadra.sobreSeccion,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (arrastrable) {
      final arrastre = Material(
        color: Colors.transparent,
        child: CartaJugador(datos, ancho: ancho),
      );
      final fantasma = Opacity(opacity: .3, child: carta);
      // Con ratón se arrastra directamente; en pantallas táctiles, tras una
      // pulsación larga, para no confundirlo con desplazar la página.
      carta = MediaQuery.sizeOf(context).width >= anchoAmplio
          ? Draggable<MiembroEquipo>(
              data: miembro,
              feedback: arrastre,
              childWhenDragging: fantasma,
              child: carta,
            )
          : LongPressDraggable<MiembroEquipo>(
              data: miembro,
              feedback: arrastre,
              childWhenDragging: fantasma,
              child: carta,
            );
    }
    if (alRecibir case final recibir?) {
      final dentro = carta;
      carta = DragTarget<MiembroEquipo>(
        onWillAcceptWithDetails: (d) => d.data.usuarioId != miembro.usuarioId,
        onAcceptWithDetails: (d) => recibir(d.data),
        builder: (_, candidatos, _) => _Resaltado(
          activo: candidatos.isNotEmpty,
          ancho: ancho,
          child: dentro,
        ),
      );
    }
    return carta;
  }
}

/// Una carta que abre la ficha del miembro al pulsarla.
class CartaPulsable extends StatelessWidget {
  const CartaPulsable({
    super.key,
    required this.datos,
    required this.ancho,
    required this.etiqueta,
    this.alPulsar,
    this.mensaje,
  });

  final DatosCarta datos;
  final double ancho;
  final String etiqueta;
  final VoidCallback? alPulsar;

  /// Texto de ayuda al pasar el ratón; por defecto, cambiar la ficha.
  final String? mensaje;

  @override
  Widget build(BuildContext context) {
    final carta = CartaJugador(datos, ancho: ancho);
    if (alPulsar == null) return carta;
    return Tooltip(
      message: mensaje ?? 'Cambiar posición y dorsal de $etiqueta',
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: alPulsar, child: carta),
        ),
      ),
    );
  }
}

/// Pista de fútbol sala en morado, con franjas de césped y sus líneas.
class _Pista extends CustomPainter {
  const _Pista();

  @override
  void paint(Canvas canvas, Size t) {
    final franja = t.height / 10;
    for (var i = 0; i < 10; i++) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * franja, t.width, franja),
        Paint()
          ..color = TemaSquadra.colorPlantilla.withValues(
            alpha: i.isEven ? .16 : .08,
          ),
      );
    }
    final linea = Paint()
      ..color = const Color(0x8CE8E4F8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    const m = _margenPista;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(m, m, t.width - m, t.height - m),
        const Radius.circular(4),
      ),
      linea,
    );
    canvas.drawLine(
      Offset(m, t.height / 2),
      Offset(t.width - m, t.height / 2),
      linea,
    );
    canvas.drawCircle(Offset(t.width / 2, t.height / 2), t.width * .11, linea);
    // Áreas: semicírculos en cada portería.
    final r = t.width * .2;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(t.width / 2, m), radius: r),
      0,
      pi,
      false,
      linea,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(t.width / 2, t.height - m), radius: r),
      pi,
      pi,
      false,
      linea,
    );
  }

  @override
  bool shouldRepaint(_Pista anterior) => false;
}

/// Ficha de un miembro: su posición en la pista y su dorsal.
class EditorFicha extends StatefulWidget {
  const EditorFicha({
    super.key,
    required this.miembro,
    required this.guardar,
    required this.alCaducar,
  });

  final MiembroEquipo miembro;
  final Future<void> Function(String? posicion, int? dorsal) guardar;
  final VoidCallback alCaducar;

  @override
  State<EditorFicha> createState() => _EditorFichaState();
}

class _EditorFichaState extends State<EditorFicha> {
  late String? _posicion = widget.miembro.posicion;
  late final _dorsal = TextEditingController(
    text: widget.miembro.dorsal?.toString() ?? '',
  );
  bool _guardando = false;
  String? _error;

  static const _posiciones = [
    ('portero', 'Portero'),
    ('cierre', 'Cierre'),
    ('ala', 'Ala'),
    ('pivot', 'Pívot'),
  ];

  @override
  void dispose() {
    _dorsal.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final texto = _dorsal.text.trim();
    final dorsal = texto.isEmpty ? null : int.tryParse(texto);
    if (texto.isNotEmpty && (dorsal == null || dorsal < 1 || dorsal > 99)) {
      setState(() => _error = 'El dorsal va del 1 al 99.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(_posicion, dorsal);
      if (mounted) Navigator.pop(context);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorEquipo(causa);
      if (error is SesionCaducada) {
        Navigator.pop(context);
        widget.alCaducar();
        return;
      }
      setState(() {
        _guardando = false;
        _error = error.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: TituloHoja(
      'Ficha de ${widget.miembro.nombre}',
      nota: 'Su sitio en la pista y su dorsal.',
      tamano: 24,
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (valor, etiqueta) in _posiciones)
              ChoiceChip(
                label: Text(etiqueta),
                selected: _posicion == valor,
                onSelected: _guardando
                    ? null
                    : (_) => setState(() => _posicion = valor),
              ),
            ChoiceChip(
              label: const Text('Sin posición'),
              selected: _posicion == null,
              onSelected: _guardando
                  ? null
                  : (_) => setState(() => _posicion = null),
            ),
          ],
        ),
        TextField(
          controller: _dorsal,
          enabled: !_guardando,
          keyboardType: TextInputType.number,
          maxLength: 2,
          decoration: const InputDecoration(
            labelText: 'Dorsal',
            helperText: 'Del 1 al 99; vacío si no tiene.',
          ),
          onSubmitted: (_) => _guardar(),
        ),
        if (_error case final error?)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _guardando ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _guardando ? null : _guardar,
        child: const Text('Guardar ficha'),
      ),
    ],
  );
}
