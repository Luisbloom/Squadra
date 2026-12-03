import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

typedef Linea = ({int goles, int asistencias});

class Acta {
  const Acta({
    required this.golesFavor,
    required this.golesContra,
    required this.votoHasta,
    this.estadisticas = const {},
  });

  factory Acta.desdeJson(Map json) => Acta(
    golesFavor: json['goles_favor'] as int,
    golesContra: json['goles_contra'] as int,
    votoHasta: DateTime.parse(json['voto_hasta'] as String).toLocal(),
    estadisticas: {
      for (final MapEntry(:key, :value)
          in (json['estadisticas'] as Map? ?? const {}).entries)
        key as String: (
          goles: (value as Map)['goles'] as int,
          asistencias: value['asistencias'] as int,
        ),
    },
  );

  final int golesFavor, golesContra;
  final DateTime votoHasta;
  final Map<String, Linea> estadisticas;

  bool abierta(DateTime ahora) => votoHasta.isAfter(ahora);
}

/// Lo que queda de votación, en palabras: «3 h 20 min», «12 min».
String tiempoRestante(DateTime hasta, DateTime ahora) {
  final queda = hasta.difference(ahora);
  if (queda.inMinutes < 1) return 'menos de un minuto';
  final horas = queda.inHours;
  final minutos = queda.inMinutes % 60;
  return horas == 0
      ? '$minutos min'
      : minutos == 0
      ? '$horas h'
      : '$horas h $minutos min';
}

/// Formulario del acta. Guarda él mismo para no perder lo escrito si falla.
class FormularioActa extends StatefulWidget {
  const FormularioActa({
    super.key,
    required this.convocados,
    required this.guardar,
    this.anterior,
  });

  /// Identificador → nombre, en el orden en que se muestran.
  final Map<String, String> convocados;
  final Acta? anterior;
  final Future<String?> Function(int favor, int contra, Map<String, Linea>)
  guardar;

  @override
  State<FormularioActa> createState() => _FormularioActaState();
}

class _FormularioActaState extends State<FormularioActa> {
  late int _favor = widget.anterior?.golesFavor ?? 0;
  late int _contra = widget.anterior?.golesContra ?? 0;
  late final Map<String, Linea> _lineas = {
    for (final id in widget.convocados.keys)
      id: widget.anterior?.estadisticas[id] ?? (goles: 0, asistencias: 0),
  };
  bool _guardando = false;
  String? _error;

  int get _goles => _lineas.values.fold(0, (s, l) => s + l.goles);
  int get _asistencias => _lineas.values.fold(0, (s, l) => s + l.asistencias);

  String? get _incoherencia => _goles > _favor || _asistencias > _favor
      ? 'Hay más goles o asistencias que goles a favor.'
      : null;

  Future<void> _enviar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    final error = await widget.guardar(_favor, _contra, _lineas);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _guardando = false;
        _error = error;
      });
    }
  }

  Widget _contador(
    String etiqueta,
    int valor,
    ValueChanged<int> cambiar, {
    bool grande = false,
  }) {
    final estilo = TextStyle(
      fontFamily: TemaSquadra.marcador,
      fontWeight: FontWeight.w600,
      fontSize: grande ? 40 : 24,
      height: 1,
      fontFeatures: TemaSquadra.cifras,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Restar $etiqueta',
          onPressed: _guardando || valor == 0 ? null : () => cambiar(valor - 1),
          icon: const Icon(Icons.remove),
        ),
        Semantics(
          label: '$etiqueta: $valor',
          excludeSemantics: true,
          child: SizedBox(
            width: grande ? 44 : 28,
            child: Text('$valor', textAlign: TextAlign.center, style: estilo),
          ),
        ),
        IconButton(
          tooltip: 'Sumar $etiqueta',
          onPressed: _guardando || valor == 99
              ? null
              : () => cambiar(valor + 1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final incoherencia = _incoherencia;
    return AlertDialog(
      title: Text(
        widget.anterior == null ? 'Acta del partido' : 'Corregir acta',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                children: [
                  Column(
                    children: [
                      const Text('A favor'),
                      _contador(
                        'goles a favor',
                        _favor,
                        (v) => setState(() => _favor = v),
                        grande: true,
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('En contra'),
                      _contador(
                        'goles en contra',
                        _contra,
                        (v) => setState(() => _contra = v),
                        grande: true,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Goles y asistencias', style: textos.titleSmall),
              if (widget.convocados.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Este partido no tiene convocados.'),
                ),
              for (final MapEntry(key: id, value: nombre)
                  in widget.convocados.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(nombre, overflow: TextOverflow.ellipsis),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sports_soccer, size: 18),
                          _contador(
                            'goles de $nombre',
                            _lineas[id]!.goles,
                            (v) => setState(
                              () => _lineas[id] = (
                                goles: v,
                                asistencias: _lineas[id]!.asistencias,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Asist.'),
                          _contador(
                            'asistencias de $nombre',
                            _lineas[id]!.asistencias,
                            (v) => setState(
                              () => _lineas[id] = (
                                goles: _lineas[id]!.goles,
                                asistencias: v,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (incoherencia ?? _error case final mensaje?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    mensaje,
                    style: const TextStyle(color: TemaSquadra.error),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando || incoherencia != null ? null : _enviar,
          child: Text(
            _guardando
                ? 'Guardando…'
                : _error != null
                ? 'Reintentar'
                : 'Guardar acta',
          ),
        ),
      ],
    );
  }
}

/// Elegir al MVP entre los convocados (sin uno mismo).
class DialogoVotoMvp extends StatelessWidget {
  const DialogoVotoMvp({
    super.key,
    required this.candidatos,
    required this.cierre,
    this.miVoto,
  });

  final Map<String, String> candidatos;
  final String? miVoto;
  final DateTime cierre;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: const Text('¿Quién ha sido el MVP?'),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Text(
          'Tu voto es secreto. Puedes cambiarlo hasta que cierre, '
          'dentro de ${tiempoRestante(cierre, DateTime.now())}.',
        ),
      ),
      for (final MapEntry(key: id, value: nombre) in candidatos.entries)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, id),
          child: Row(
            children: [
              Icon(
                id == miVoto ? Icons.star : Icons.star_border,
                color: id == miVoto ? TemaSquadra.acento : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(nombre)),
              if (id == miVoto) const Text('Tu voto'),
            ],
          ),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}

/// Resultado, goleadores, voto y MVP de un partido ya empezado.
class ResumenActa extends StatelessWidget {
  const ResumenActa({
    super.key,
    required this.acta,
    required this.ahora,
    required this.nombres,
    required this.mvp,
    required this.miVoto,
    required this.puedeVotar,
    required this.puedeEditar,
    required this.ocupado,
    required this.editar,
    required this.votar,
  });

  final Acta? acta;
  final DateTime ahora;
  final Map<String, String> nombres;
  final List<String> mvp;
  final String? miVoto;
  final bool puedeVotar, puedeEditar, ocupado;
  final VoidCallback editar, votar;

  String _nombre(String id) => nombres[id] ?? 'Antiguo miembro';

  @override
  Widget build(BuildContext context) {
    final acta = this.acta;
    if (acta == null) {
      return puedeEditar
          ? TextButton.icon(
              onPressed: ocupado ? null : editar,
              icon: const Icon(Icons.edit_note),
              label: const Text('Rellenar acta'),
            )
          : const Text('Pendiente del acta del partido');
    }
    final abierta = acta.abierta(ahora);
    final goleadores = [
      for (final MapEntry(:key, :value) in acta.estadisticas.entries)
        if (value.goles > 0)
          value.goles == 1 ? _nombre(key) : '${_nombre(key)} (${value.goles})',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Semantics(
          label: 'Resultado: ${acta.golesFavor} a ${acta.golesContra}',
          excludeSemantics: true,
          child: Text(
            'RESULTADO  ${acta.golesFavor} – ${acta.golesContra}',
            style: const TextStyle(
              fontFamily: TemaSquadra.marcador,
              fontWeight: FontWeight.w600,
              fontSize: 26,
              height: 1.1,
              fontFeatures: TemaSquadra.cifras,
            ),
          ),
        ),
        if (goleadores.isNotEmpty) Text('Goles: ${goleadores.join(', ')}'),
        if (!abierta)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star, color: TemaSquadra.acento, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  mvp.isEmpty
                      ? 'Nadie votó al MVP'
                      : 'MVP · ${mvp.map(_nombre).join(' y ')}',
                  style: const TextStyle(color: TemaSquadra.acentoTinta),
                ),
              ),
            ],
          ),
        if (abierta)
          Text(
            'Votación del MVP abierta · cierra en ${tiempoRestante(acta.votoHasta, ahora)}',
          ),
        Wrap(
          spacing: 8,
          children: [
            if (abierta && puedeVotar)
              TextButton.icon(
                onPressed: ocupado ? null : votar,
                icon: const Icon(Icons.star_border),
                label: Text(miVoto == null ? 'Votar MVP' : 'Cambiar voto MVP'),
              ),
            if (abierta && puedeEditar)
              TextButton.icon(
                onPressed: ocupado ? null : editar,
                icon: const Icon(Icons.edit_note),
                label: const Text('Corregir acta'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Cuándo empieza el partido, en la hora local del dispositivo.
DateTime inicioDe(DateTime fecha, String hora) {
  final partes = hora.split(':');
  return DateTime(
    fecha.year,
    fecha.month,
    fecha.day,
    int.parse(partes[0]),
    int.parse(partes[1]),
  );
}
