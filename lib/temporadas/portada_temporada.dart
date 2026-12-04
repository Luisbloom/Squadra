import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:squadra/comun/lectura.dart';
import 'package:flutter/material.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

/// Color de cada sección: lleno en la portada, acento dentro de la carpeta.
Color colorSeccion(SeccionTemporada seccion) => switch (seccion) {
  SeccionTemporada.agenda => TemaSquadra.colorAgenda,
  SeccionTemporada.gastos => TemaSquadra.colorGastos,
  SeccionTemporada.balance => TemaSquadra.colorBalance,
  SeccionTemporada.miembros => TemaSquadra.colorPlantilla,
  SeccionTemporada.documentos => TemaSquadra.colorDocumentos,
};

typedef _Datos = (
  List<Actividad>,
  List<Gasto>,
  List<MiembroEquipo>,
  List<SaldoMiembro>,
  Map<String, EstadisticasCarta>,
);

/// Portada de la temporada al estilo del menú de un juego de fútbol: cada
/// bloque lleva el color de su sección y abre esa sección.
class PortadaTemporada extends StatefulWidget {
  const PortadaTemporada({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alIr,
    this.servicioAgenda,
    this.servicioGastos,
    this.servicioEquipo,
  });

  final String cuenta;
  final Temporada temporada;
  final ValueChanged<SeccionTemporada> alIr;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;
  final ServicioEquipo? servicioEquipo;

  @override
  State<PortadaTemporada> createState() => _PortadaTemporadaState();
}

class _PortadaTemporadaState extends State<PortadaTemporada> {
  late Future<_Datos> _datos = _leer();
  StreamSubscription<EventoAgenda>? _cambiosAgenda;
  Timer? _reconexion;

  late final _agenda = widget.servicioAgenda ?? AgendaSupabase();

  /// Tras un «Voy» basta con releer esa actividad; lo demás no cambia.
  void _actualizar(String actividad) {
    if (!mounted) return;
    final previos = _datos;
    setState(() {
      _datos = previos
          .then((datos) async {
            final (agenda, gastos, miembros, saldos, estadisticas) = datos;
            final leidas = await _agenda.listar(
              widget.cuenta,
              widget.temporada.id,
              solo: {actividad},
            );
            return (
              conCambios(agenda, {actividad}, leidas),
              gastos,
              miembros,
              saldos,
              estadisticas,
            );
          })
          .catchError((Object _) => _leer());
    });
  }

  void _recargar() {
    if (mounted) {
      setState(() {
        _datos = _leer();
      });
    }
  }

  void _escuchar() {
    _reconexion = null;
    _cambiosAgenda?.cancel();
    _cambiosAgenda = _agenda
        .vigilar(widget.cuenta, widget.temporada.id)
        .listen(
          (evento) {
            if (evento == EventoAgenda.desconectada) return _alDesconectar();
            _reconexion?.cancel();
            _reconexion = null;
            if (evento.actividad case final cambiada?) {
              _actualizar(cambiada);
            } else {
              _recargar();
            }
          },
          onError: (Object _) {
            _recargar();
            _alDesconectar();
          },
        );
  }

  // El SDK reintenta los cortes de red; un canal cerrado del todo necesita
  // una suscripción nueva. Al volver, «conectada» relee la portada.
  void _alDesconectar() {
    if (mounted) _reconexion ??= Timer(const Duration(seconds: 10), _escuchar);
  }

  @override
  void dispose() {
    _reconexion?.cancel();
    _cambiosAgenda?.cancel();
    super.dispose();
  }

  Future<_Datos> _leer() async {
    final id = widget.temporada.id;
    final servicioGastos = widget.servicioGastos ?? GastosSupabase();
    final gastos = servicioGastos.listar(widget.cuenta, id)..ignore();
    final saldos = servicioGastos.saldos(widget.cuenta, id)..ignore();
    final equipo = widget.servicioEquipo ?? EquipoSupabase();
    final miembros = equipo.miembros(widget.cuenta, id)..ignore();
    // Sin estadísticas las cartas siguen saliendo, en plata.
    final estadisticas = Future.sync(
      () => equipo.estadisticas(widget.cuenta, id),
    ).then((v) => v, onError: (_) => const <String, EstadisticasCarta>{});
    if (!widget.temporada.archivada && _cambiosAgenda == null) _escuchar();
    final agenda = await _agenda.listar(widget.cuenta, id);
    return (
      agenda,
      await gastos,
      await miembros,
      await saldos,
      await estadisticas,
    );
  }

  @override
  Widget build(BuildContext context) => Lectura<_Datos>(
    clave: ('portada', widget.cuenta, widget.temporada.id),
    futuro: _datos,
    cargando: const LinearProgressIndicator(
      semanticsLabel: 'Cargando la portada',
    ),
    error: (_) => ErrorLecturaTemporada(
      'No se pudo cargar la portada de la temporada.',
      reintentar: _recargar,
    ),
    datos: (datos) {
      final (agenda, gastos, miembros, saldos, estadisticas) = datos;
      final ahora = DateTime.now();
      final cita = proximaActividad(agenda, ahora);
      final encuentro = partidoParaAlineacion(
        agenda,
        ahora,
        incluirAnterior: true,
      );
      final referencia = cita == encuentro
          ? 'Próximo partido'
          : 'Último partido';
      return LayoutBuilder(
        builder: (context, limites) {
          final amplio = limites.maxWidth >= 720;
          final partido = SizedBox(
            height: amplio ? 300 : 260,
            child: PartidoDeLaSemana(
              cita: cita,
              equipo: widget.temporada.datos.equipo,
              escudo: widget.temporada.escudo,
              alPulsar: () => widget.alIr(SeccionTemporada.agenda),
            ),
          );
          void abrirPlantilla() => widget.alIr(SeccionTemporada.miembros);
          final plantilla = encuentro == null
              ? Material(
                  color: TemaSquadra.pistaNoche,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SizedBox(
                            width: min(limites.maxWidth * .72, 420.0),
                            height: double.infinity,
                            child: Image.asset(
                              'recursos/imagenes/temporada.jpg',
                              fit: BoxFit.cover,
                              alignment: const Alignment(.7, -.55),
                              cacheWidth: 840,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                TemaSquadra.pistaNoche,
                                Color(0xEF231B39),
                                Color(0x44231B39),
                              ],
                              stops: [0, .45, 1],
                            ),
                          ),
                        ),
                      ),
                      Material(
                        color: Colors.transparent,
                        child: ListTile(
                          tileColor: Colors.transparent,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          leading: EscudoEquipo(
                            imagen: widget.temporada.escudo,
                            texto: iniciales(
                              widget.temporada.datos.equipo.toUpperCase(),
                            ),
                            fondo: TemaSquadra.colorPlantilla,
                            tinta: TemaSquadra.pistaNoche,
                            tamano: 40,
                          ),
                          title: const Text(
                            'Equipo completo',
                            style: TextStyle(
                              color: Colors.white,
                              fontFamily: TemaSquadra.marcador,
                              fontSize: 24,
                            ),
                          ),
                          subtitle: Text(
                            '${widget.temporada.datos.equipo} · ${miembros.length} ${miembros.length == 1 ? 'integrante' : 'integrantes'}',
                            style: const TextStyle(color: Colors.white),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: Colors.white,
                          ),
                          onTap: abrirPlantilla,
                        ),
                      ),
                    ],
                  ),
                )
              : _Plantilla(
                  cartas: cartasDelPartido(
                    cartasDelEquipo(
                      miembros,
                      escudo: widget.temporada.escudo,
                      estadisticas: estadisticas,
                    ),
                    encuentro,
                  ),
                  encuentro: '$referencia · ${encuentro.titulo}',
                  cuenta: widget.cuenta,
                  alPulsar: abrirPlantilla,
                );
          final mercado = _Mercado(
            gastos: gastos,
            alPulsar: () => widget.alIr(SeccionTemporada.gastos),
          );
          final objetivos = _Objetivos(
            temporada: widget.temporada,
            saldos: saldos,
            cuenta: widget.cuenta,
            alPulsar: () => widget.alIr(SeccionTemporada.balance),
          );
          final documentos = SizedBox(
            height: 110,
            child: MosaicoPortada(
              color: TemaSquadra.colorDocumentos,
              foto: 'recursos/imagenes/documentos.jpg',
              encuadre: const Alignment(.2, .3),
              titulo: 'Documentos',
              subtitulo: 'Reservas de pista, reglamentos y recibos del equipo.',
              accion: 'Ver documentos',
              alPulsar: () => widget.alIr(SeccionTemporada.documentos),
              child: const SizedBox.shrink(),
            ),
          );
          if (amplio && encuentro != null) {
            const alto = 300.0, hueco = 16.0;
            return Column(
              spacing: hueco,
              children: [
                SizedBox(
                  height: alto * 2 + hueco,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: hueco,
                    children: [
                      Expanded(flex: 5, child: plantilla),
                      Expanded(
                        flex: 8,
                        child: Column(
                          spacing: hueco,
                          children: [
                            partido,
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: hueco,
                                children: [
                                  Expanded(child: mercado),
                                  Expanded(child: objetivos),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                documentos,
              ],
            );
          }
          return Column(
            spacing: 12,
            children: [
              partido,
              if (encuentro == null)
                plantilla
              else
                SizedBox(height: 380, child: plantilla),
              if (amplio)
                SizedBox(
                  height: 210,
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(child: mercado),
                      Expanded(child: objetivos),
                    ],
                  ),
                )
              else ...[
                SizedBox(height: 210, child: mercado),
                SizedBox(height: 210, child: objetivos),
              ],
              documentos,
            ],
          );
        },
      );
    },
  );
}

/// El próximo partido (o la próxima cita) sobre la foto del pabellón.
class PartidoDeLaSemana extends StatelessWidget {
  const PartidoDeLaSemana({
    super.key,
    required this.cita,
    required this.equipo,
    this.escudo,
    required this.alPulsar,
    this.titulo,
    this.subtitulo,
    this.accion = 'Ver agenda',
    this.pie,
  });
  final Actividad? cita;
  final String equipo;
  final Uint8List? escudo;
  final VoidCallback? alPulsar;

  /// Para usar el bloque como portada de una temporada: su nombre, sus datos
  /// y, debajo del marcador, sus cifras.
  final String? titulo, subtitulo;
  final String accion;
  final Widget? pie;

  @override
  Widget build(BuildContext context) {
    final cita = this.cita;
    final ahora = DateTime.now();
    final rival = cita == null
        ? null
        : RegExp(
            r'(?:contra|vs\.?|frente a)\s+(.+)$',
            caseSensitive: false,
          ).firstMatch(cita.titulo)?.group(1);
    return MosaicoPortada(
      color: TemaSquadra.colorAgenda,
      titulo: titulo ?? 'Agenda',
      mayusculas: titulo == null,
      subtitulo:
          subtitulo ??
          (cita == null
              ? 'No hay nada en el calendario.'
              : [
                  if (titulo == null)
                    cita.categoria == CategoriaActividad.partido
                        ? 'Próximo partido'
                        : 'Próxima cita',
                  diaLargo(cita.fecha),
                  ?cita.pabellon,
                  if (cita.convocatoria case final c?) 'convocatoria $c',
                ].join(' · ')),
      accion: alPulsar == null ? null : accion,
      alPulsar: alPulsar,
      fondo: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            cita?.categoria == CategoriaActividad.partido || cita == null
                ? 'recursos/imagenes/pabellon.jpg'
                : 'recursos/imagenes/agenda.jpg',
            fit: BoxFit.cover,
            alignment: const Alignment(.4, -.2),
            excludeFromSemantics: true,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xF20B1D3D), const Color(0x400B1D3D)],
              ),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: pie == null
            ? MainAxisAlignment.center
            : MainAxisAlignment.end,
        spacing: 10,
        children: [
          Flexible(child: _marcador(cita, rival, ahora)),
          if (pie != null)
            Flexible(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: pie,
              ),
            ),
        ],
      ),
    );
  }

  Widget _marcador(Actividad? cita, String? rival, DateTime ahora) =>
      cita == null
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: FittedBox(
            child: Row(
              spacing: 16,
              children: [
                EscudoEquipo(
                  imagen: escudo,
                  texto: 'SQ',
                  fondo: TemaSquadra.colorAgenda,
                  tinta: TemaSquadra.linea,
                ),
                Text(
                  cita.inicio,
                  style: const TextStyle(
                    fontFamily: TemaSquadra.marcador,
                    fontWeight: FontWeight.w600,
                    fontSize: 64,
                    height: 1,
                    color: TemaSquadra.linea,
                  ),
                ),
                if (rival != null) ...[
                  EscudoEquipo(
                    texto: iniciales(rival),
                    fondo: TemaSquadra.linea,
                    tinta: TemaSquadra.pistaNoche,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rival,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                          color: TemaSquadra.linea,
                        ),
                      ),
                      Text(
                        cuentaAtras(cita.fecha, ahora),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF9CC6FF),
                        ),
                      ),
                    ],
                  ),
                ] else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cita.titulo,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                          color: TemaSquadra.linea,
                        ),
                      ),
                      Text(
                        cuentaAtras(cita.fecha, ahora),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF9CC6FF),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
}

/// «SQ», «AL»: las iniciales de las palabras en mayúscula del nombre.
String iniciales(String nombre) => nombre
    .split(RegExp(r'\s+'))
    .where((p) => p.isNotEmpty && p[0] == p[0].toUpperCase())
    .take(2)
    .map((p) => p[0])
    .join();

const _diasSemana = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
const _mesesCortos = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// «Sábado 28 nov».
String diaLargo(DateTime fecha) =>
    '${_diasSemana[fecha.weekday - 1]} ${fecha.day} ${_mesesCortos[fecha.month - 1]}';

/// Escudo con forma de blasón e iniciales.
class EscudoEquipo extends StatelessWidget {
  const EscudoEquipo({
    super.key,
    required this.texto,
    required this.fondo,
    required this.tinta,
    this.tamano = 64,
    this.imagen,
  });

  final String texto;
  final Uint8List? imagen;
  final Color fondo, tinta;
  final double tamano;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: imagen != null
        ? Image.memory(
            imagen!,
            width: tamano,
            height: tamano * 1.12,
            fit: BoxFit.contain,
          )
        : ClipPath(
            clipper: const _Blason(),
            child: Container(
              width: tamano,
              height: tamano * 1.12,
              color: fondo,
              alignment: Alignment.center,
              child: Text(
                texto,
                style: TextStyle(
                  fontFamily: TemaSquadra.marcador,
                  fontWeight: FontWeight.w600,
                  fontSize: tamano * .42,
                  color: tinta,
                ),
              ),
            ),
          ),
  );
}

class _Blason extends CustomClipper<Path> {
  const _Blason();

  @override
  Path getClip(Size t) => Path()
    ..moveTo(t.width / 2, 0)
    ..lineTo(t.width, t.height * .18)
    ..lineTo(t.width * .92, t.height * .72)
    ..lineTo(t.width / 2, t.height)
    ..lineTo(t.width * .08, t.height * .72)
    ..lineTo(0, t.height * .18)
    ..close();

  @override
  bool shouldReclip(_Blason anterior) => false;
}

class _Plantilla extends StatelessWidget {
  const _Plantilla({
    required this.cartas,
    required this.encuentro,
    required this.cuenta,
    required this.alPulsar,
  });

  /// Por orden de alta, como en la sección: así sale la misma alineación.
  final List<(MiembroEquipo, DatosCarta)> cartas;
  final String encuentro;
  final String cuenta;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final (:pista, :banquillo, :libres) = alinear(cartas);
    final suplentes = [
      for (final b in banquillo)
        if (b.$1.cargo != 'entrenador') b,
    ];
    return MosaicoPortada(
      color: TemaSquadra.colorPlantilla,
      titulo: 'Plantilla',
      subtitulo: encuentro,
      accion: 'Ver plantilla',
      alPulsar: alPulsar,
      child: Semantics(
        label: [
          'Titulares: ${pista.isEmpty ? 'ninguno' : pista.map((c) => c.$1.nombre).join(', ')}',
          'Banquillo: ${suplentes.isEmpty ? 'vacío' : suplentes.map((c) => c.$1.nombre).join(', ')}',
        ].join('. '),
        excludeSemantics: true,
        child: LayoutBuilder(
          builder: (context, limites) {
            final conBanquillo =
                suplentes.isNotEmpty && limites.maxHeight > 190;
            // 12 px de aire entre el campo y el banquillo.
            final altoBanquillo = conBanquillo ? 64.0 : 0.0;
            final altoCampo = limites.maxHeight - altoBanquillo;
            final ancho = min(limites.maxWidth, altoCampo / 1.15);
            // Cartas en 1-2-1, cada una entera dentro del campo y sin pisarse
            // en vertical: cuatro filas (pívot, alas, cierre y portero).
            final carta = min(ancho * .25, altoCampo * .15).clamp(36.0, 96.0);
            final altoCarta = carta * 212 / 150;
            final libreX = ancho - carta - 8;
            final libreY = altoCampo - altoCarta - 8;
            Offset sitio(Offset fraccion) =>
                Offset(4 + fraccion.dx * libreX, 4 + fraccion.dy * libreY);
            return Column(
              children: [
                SizedBox(
                  width: ancho,
                  height: altoCampo,
                  child: CustomPaint(
                    painter: const _CampoTiza(),
                    child: Stack(
                      children: [
                        for (final (posicion, fraccion) in libres)
                          Positioned(
                            left: sitio(fraccion).dx,
                            top: sitio(fraccion).dy,
                            child: HuecoVacio(
                              abreviatura: abreviaturaPosicion(
                                posicion,
                                'jugador',
                              ),
                              ancho: carta,
                            ),
                          ),
                        for (final (m, datos, fraccion) in pista)
                          Positioned(
                            left: sitio(fraccion).dx,
                            top: sitio(fraccion).dy,
                            // La tuya brilla.
                            child: m.usuarioId == cuenta
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      boxShadow: [
                                        BoxShadow(
                                          color: TemaSquadra.destacado
                                              .withValues(alpha: .75),
                                          blurRadius: 18,
                                        ),
                                      ],
                                    ),
                                    child: CartaJugador(datos, ancho: carta),
                                  )
                                : CartaJugador(datos, ancho: carta),
                          ),
                      ],
                    ),
                  ),
                ),
                if (conBanquillo)
                  SizedBox(
                    height: altoBanquillo,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _BanquilloMini(
                        suplentes: suplentes,
                        cuenta: cuenta,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// El banquillo en una línea: las fichas en pequeño, solapadas, y cuántos son.
class _BanquilloMini extends StatelessWidget {
  const _BanquilloMini({required this.suplentes, required this.cuenta});
  final List<(MiembroEquipo, DatosCarta)> suplentes;
  final String cuenta;

  @override
  Widget build(BuildContext context) {
    const visibles = 7, tamano = 32.0, paso = 22.0;
    final mostrados = suplentes.take(visibles).toList();
    final resto = suplentes.length - mostrados.length;
    return Row(
      spacing: 10,
      children: [
        const Text(
          'BANQUILLO',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: .8,
            color: Color(0xCCFFFFFF),
          ),
        ),
        // Cartas pequeñas solapadas, como un mazo abierto.
        SizedBox(
          width:
              paso * (mostrados.length - 1) + tamano + (resto > 0 ? paso : 0),
          height: tamano * 212 / 150,
          child: Stack(
            children: [
              for (final (i, (_, carta)) in mostrados.indexed)
                Positioned(
                  left: i * paso,
                  child: CartaJugador(carta, ancho: tamano),
                ),
              if (resto > 0)
                Positioned(
                  left: mostrados.length * paso,
                  top: (tamano * 212 / 150 - tamano) / 2,
                  child: Container(
                    width: tamano,
                    height: tamano,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF2B3038),
                    ),
                    child: Text(
                      '+$resto',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: Text(
            '${suplentes.length} de ${maximoEnActa - jugadoresEnPista}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Color(0xB3FFFFFF)),
          ),
        ),
      ],
    );
  }
}

/// Media pista a tiza: banda, línea de medio campo, círculo central y áreas.
class _CampoTiza extends CustomPainter {
  const _CampoTiza();

  @override
  void paint(Canvas canvas, Size t) {
    final tiza = Paint()
      ..color = const Color(0x47FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final campo = Rect.fromLTWH(1, 1, t.width - 2, t.height - 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(campo, const Radius.circular(6)),
      Paint()..color = const Color(0x2614171C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(campo, const Radius.circular(6)),
      tiza,
    );
    final centro = campo.center;
    canvas.drawLine(
      Offset(campo.left, centro.dy),
      Offset(campo.right, centro.dy),
      tiza,
    );
    canvas.drawCircle(centro, t.width * .12, tiza);
    final area = t.width * .24;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(centro.dx, campo.top), radius: area),
      0,
      pi,
      false,
      tiza,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(centro.dx, campo.bottom), radius: area),
      pi,
      pi,
      false,
      tiza,
    );
  }

  @override
  bool shouldRepaint(_CampoTiza anterior) => false;
}

class _Mercado extends StatelessWidget {
  const _Mercado({required this.gastos, required this.alPulsar});
  final List<Gasto> gastos;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final recientes = [...gastos]..sort((a, b) => b.fecha.compareTo(a.fecha));
    return MosaicoPortada(
      color: TemaSquadra.colorGastos,
      foto: 'recursos/imagenes/gastos.jpg',
      encuadre: const Alignment(.3, -.2),
      titulo: 'Gastos compartidos',
      subtitulo:
          'Gastos de miembros: ${euros(gastos.fold(0, (s, g) => s + g.importe))}',
      accion: 'Abrir gastos',
      alPulsar: alPulsar,
      child: recientes.isEmpty
          ? const Text(
              'Todavía no hay gastos compartidos.',
              style: TextStyle(color: TemaSquadra.linea),
            )
          : SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                children: [
                  for (final g in recientes.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0x24FFFFFF)),
                        ),
                      ),
                      child: Row(
                        spacing: 8,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            flex: 3,
                            child: Text(
                              g.concepto,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                color: TemaSquadra.linea,
                              ),
                            ),
                          ),
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                euros(g.importe),
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: TemaSquadra.marcador,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 22,
                                  color: TemaSquadra.linea,
                                  fontFeatures: TemaSquadra.cifras,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Objetivos extends StatelessWidget {
  const _Objetivos({
    required this.temporada,
    required this.saldos,
    required this.cuenta,
    required this.alPulsar,
  });
  final Temporada temporada;
  final List<SaldoMiembro> saldos;
  final String cuenta;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final hoy = DateTime.now();
    final total = temporada.datos.fin.difference(temporada.datos.inicio).inDays;
    final jugada = total <= 0
        ? 1.0
        : (hoy.difference(temporada.datos.inicio).inDays / total).clamp(
            0.0,
            1.0,
          );
    final alDia = saldos.where((s) => s.saldo == 0).length;
    final mio = saldos.where((s) => s.usuarioId == cuenta).firstOrNull;
    return MosaicoPortada(
      color: TemaSquadra.colorBalance,
      foto: 'recursos/imagenes/balance.jpg',
      encuadre: const Alignment(.4, .3),
      titulo: 'Tesorería',
      subtitulo: mio == null
          ? 'Saldos y temporada'
          : 'Tu saldo: ${estadoSaldo(mio.saldo).toLowerCase()} ${euros(mio.saldo.abs())}',
      accion: 'Ver tesorería',
      alPulsar: alPulsar,
      // Desplazable sin gestos: con letra grande se recorta sin desbordar.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          spacing: 10,
          children: [
            _Barra('Temporada jugada', '${(jugada * 100).round()} %', jugada),
            _Barra(
              'Miembros al día',
              '$alDia de ${saldos.length}',
              saldos.isEmpty ? 0 : alDia / saldos.length,
            ),
          ],
        ),
      ),
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra(this.etiqueta, this.valor, this.avance);
  final String etiqueta, valor;
  final double avance;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              etiqueta,
              style: const TextStyle(fontSize: 14, color: TemaSquadra.linea),
            ),
          ),
          Text(
            valor,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: TemaSquadra.linea,
            ),
          ),
        ],
      ),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: avance,
          minHeight: 8,
          color: TemaSquadra.linea,
          backgroundColor: const Color(0x40000000),
        ),
      ),
    ],
  );
}
