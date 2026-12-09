import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Las cuotas que pide el responsable. Cada cargo se paga entero a la caja:
/// Stripe confirma el pago del titular. Cada jugador ve solo lo suyo.
class BloqueCuotas extends StatelessWidget {
  const BloqueCuotas({
    super.key,
    required this.cuenta,
    required this.cuotas,
    required this.pagos,
    required this.miembros,
    required this.esResponsable,
    required this.hoy,
    required this.alNueva,
    required this.alPagar,
    required this.alEliminar,
    this.alEditar,
    this.alRecibo,
  });

  final String cuenta;
  final List<Cuota> cuotas;
  final List<Pago> pagos;
  final List<MiembroEquipo> miembros;
  final bool esResponsable;
  final DateTime hoy;

  /// Null cuando no se puede cambiar nada (archivada o enviando).
  final VoidCallback? alNueva;
  final void Function(Cuota, CargoCuota)? alPagar;
  final ValueChanged<Cuota>? alEliminar;

  /// Cambiar el importe de alguien que aún no lo ha pagado.
  final void Function(Cuota, CargoCuota)? alEditar;

  /// Descargar el recibo en PDF de un pago propio ya confirmado.
  final ValueChanged<Pago>? alRecibo;

  /// El pago confirmado de [cargo] si es de quien mira, para su recibo.
  Pago? _pagoPropio(Cuota cuota, CargoCuota cargo) {
    if (cargo.usuarioId != cuenta) return null;
    final pago = pagoDelCargo(pagos, cuota.id, cargo.usuarioId);
    return pago?.estado == EstadoPago.confirmado ? pago : null;
  }

  Widget _botonRecibo(Pago pago) => OutlinedButton.icon(
    onPressed: alRecibo == null ? null : () => alRecibo!(pago),
    icon: const Icon(Icons.receipt_long_outlined),
    label: const Text('Recibo'),
  );

  String _nombre(String id) =>
      (miembros.where((m) => m.usuarioId == id).firstOrNull?.nombre ??
          'Antiguo miembro') +
      (id == cuenta ? ' (tú)' : '');

  @override
  Widget build(BuildContext context) {
    if (!esResponsable && cuotas.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        TituloHoja(
          esResponsable ? 'Cobros' : 'Tus cobros',
          nota: esResponsable
              ? 'Cuotas, inscripción, equipación… Todo se paga al equipo.'
              : null,
          tamano: 24,
        ),
        if (esResponsable)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: alNueva,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo cobro'),
            ),
          ),
        if (cuotas.isEmpty)
          const Text('Aún no hay cobros. Crea el primero con «Nuevo cobro».'),
        for (final cuota in cuotas)
          if (esResponsable)
            _cuotaResponsable(cuota)
          else
            for (final cargo in cuota.cargos.where(
              (c) => c.usuarioId == cuenta,
            ))
              _tuCuota(cuota, cargo),
      ],
    );
  }

  String _limite(Cuota cuota) => cuota.fechaLimite == null
      ? ''
      : ' · hasta el ${fechaCorta(cuota.fechaLimite!)}';

  Widget _estado(Cuota cuota, CargoCuota cargo) {
    final pago = pagoDelCargo(pagos, cuota.id, cargo.usuarioId);
    final (texto, color) = switch (pago?.estado) {
      EstadoPago.confirmado => (
        'Pagado el ${fechaCorta(pago!.fecha)} · ${pago.metodo.etiqueta}',
        TemaSquadra.destacado,
      ),
      EstadoPago.pendiente => (
        pago!.metodo == MetodoPago.tarjeta
            ? 'Pagando con tarjeta…'
            : 'Pago histórico por ${pago.metodo.etiqueta} pendiente',
        TemaSquadra.acento,
      ),
      _ when cuotaVencida(cuota, pago, hoy) => (
        'Vencida',
        TemaSquadra.negativo,
      ),
      _ => ('Pendiente', TemaSquadra.negativo),
    };
    return Text(texto, style: TextStyle(color: color));
  }

  Widget _cuotaResponsable(Cuota cuota) {
    final pagados = [
      for (final c in cuota.cargos)
        if (pagoDelCargo(pagos, cuota.id, c.usuarioId)?.estado ==
            EstadoPago.confirmado)
          c,
    ];
    final cobrado = pagados.fold(0, (s, c) => s + c.importe);
    final total = cuota.cargos.fold(0, (s, c) => s + c.importe);
    // Como `eliminar_cuota`: cualquier pago, también uno cancelado o
    // rechazado, impide borrarla para conservar el historial.
    final sinPagos = !pagos.any((p) => p.cuota == cuota.id);
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
      ),
      child: ExpansionTile(
        // Sigue abierto al volver a leer tras un cambio.
        key: PageStorageKey('cobro-${cuota.id}'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          cuota.concepto,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        subtitle: Text(
          'Cobrado ${euros(cobrado)} de ${euros(total)} · '
          '${pagados.length} de ${cuota.cargos.length} han pagado'
          '${_limite(cuota)}',
          style: const TextStyle(color: TemaSquadra.tenue),
        ),
        children: [
          for (final cargo
              in [...cuota.cargos]..sort(
                (a, b) => _nombre(a.usuarioId).compareTo(_nombre(b.usuarioId)),
              ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                '${_nombre(cargo.usuarioId)} · ${euros(cargo.importe)}',
              ),
              subtitle: _estado(cuota, cargo),
              trailing: pagoDelCargo(pagos, cuota.id, cargo.usuarioId) == null
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!cuota.deSaldo)
                          IconButton(
                            onPressed: alEditar == null
                                ? null
                                : () => alEditar!(cuota, cargo),
                            tooltip:
                                'Cambiar el importe de '
                                '${_nombre(cargo.usuarioId)}',
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        if (cargo.usuarioId == cuenta)
                          OutlinedButton(
                            onPressed: alPagar == null
                                ? null
                                : () => alPagar!(cuota, cargo),
                            child: const Text('Pagar con tarjeta'),
                          ),
                      ],
                    )
                  : switch (_pagoPropio(cuota, cargo)) {
                      final pago? => _botonRecibo(pago),
                      null => null,
                    },
            ),
          if (sinPagos)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: alEliminar == null ? null : () => alEliminar!(cuota),
                icon: const Icon(Icons.delete_outline),
                label: Text('Eliminar «${cuota.concepto}»'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tuCuota(Cuota cuota, CargoCuota cargo) {
    final sinPagar = pagoDelCargo(pagos, cuota.id, cargo.usuarioId) == null;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 6,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${cuota.concepto}${_limite(cuota)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            _estado(cuota, cargo),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            Text(
              euros(cargo.importe),
              style: const TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: 22,
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
            if (sinPagar)
              FilledButton(
                onPressed: alPagar == null
                    ? null
                    : () => alPagar!(cuota, cargo),
                child: const Text('Pagar con tarjeta'),
              ),
            if (_pagoPropio(cuota, cargo) case final pago?) _botonRecibo(pago),
          ],
        ),
      ],
    );
  }
}

/// Ventana para pedir una cuota: concepto, importe (igual para todos o
/// distinto para cada uno), a quién y una fecha límite opcional. [guardar]
/// lanza un [ErrorCuenta] si no se pudo; la ventana sigue abierta con lo
/// escrito.
class FormularioCuota extends StatefulWidget {
  const FormularioCuota({
    super.key,
    required this.cuenta,
    required this.miembros,
    required this.guardar,
  });

  final String cuenta;
  final List<MiembroEquipo> miembros;
  final Future<void> Function(
    String id,
    String concepto,
    List<String> usuarios,
    List<int> importes,
    DateTime? fechaLimite,
  )
  guardar;

  @override
  State<FormularioCuota> createState() => _FormularioCuotaState();
}

class _FormularioCuotaState extends State<FormularioCuota> {
  final _formulario = GlobalKey<FormState>();
  // El mismo id en cada reintento: un segundo envío no duplica la cuota.
  final _id = nuevoIdentificador();
  final _concepto = TextEditingController();
  final _importe = TextEditingController();
  late final _importes = {
    for (final m in widget.miembros) m.usuarioId: TextEditingController(),
  };
  // Por defecto, todos menos quien la pide.
  late final _elegidos = {
    for (final m in widget.miembros)
      if (m.usuarioId != widget.cuenta) m.usuarioId,
  };
  bool _distintos = false;
  DateTime? _limite;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _concepto.dispose();
    _importe.dispose();
    for (final c in _importes.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _importeDe(String usuario) =>
      leerEuros(_distintos ? _importes[usuario]!.text : _importe.text);

  Future<void> _elegirLimite() async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      useRootNavigator: false,
      context: context,
      initialDate: _limite ?? hoy.add(const Duration(days: 7)),
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(hoy.year + 2),
    );
    if (elegida != null) setState(() => _limite = elegida);
  }

  Future<void> _enviar() async {
    if (!_formulario.currentState!.validate()) return;
    if (_elegidos.isEmpty) {
      setState(() => _error = 'Elige al menos un miembro.');
      return;
    }
    final usuarios = [
      for (final m in widget.miembros)
        if (_elegidos.contains(m.usuarioId)) m.usuarioId,
    ];
    final importes = [for (final u in usuarios) _importeDe(u)];
    if (importes.any((i) => i == null || i <= 0)) {
      setState(() => _error = 'Pon un importe positivo a cada persona.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(_id, _concepto.text.trim(), usuarios, [
        for (final i in importes) i!,
      ], _limite);
      if (mounted) Navigator.pop(context, true);
    } on ErrorCuenta catch (error) {
      if (mounted) {
        setState(() {
          _error = error.mensaje;
          _guardando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _elegidos.fold<int?>(0, (s, u) {
      final i = _importeDe(u);
      return s == null || i == null ? null : s + i;
    });
    return AlertDialog(
      title: const Text('Nuevo cobro'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formulario,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  controller: _concepto,
                  enabled: !_guardando,
                  autofocus: true,
                  inputFormatters: [LengthLimitingTextInputFormatter(120)],
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Concepto',
                    hintText: 'Cuota de diciembre, inscripción, equipación…',
                  ),
                  validator: (valor) => (valor ?? '').trim().isEmpty
                      ? 'Escribe el concepto del cobro.'
                      : null,
                ),
                if (!_distintos)
                  TextFormField(
                    controller: _importe,
                    enabled: !_guardando,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Importe por persona',
                      suffixText: '€',
                      hintText: '0,00',
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (valor) {
                      final total = leerEuros(valor ?? '');
                      if (total == null) {
                        return 'Escribe un importe como 15,00.';
                      }
                      if (total <= 0) return 'El importe debe ser positivo.';
                      return null;
                    },
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _distintos,
                  onChanged: _guardando
                      ? null
                      : (valor) => setState(() {
                          _distintos = valor;
                          // Se parte del importe común para no reescribirlo.
                          for (final c in _importes.values) {
                            if (c.text.isEmpty) c.text = _importe.text;
                          }
                        }),
                  title: const Text('Un importe distinto para cada uno'),
                ),
                OutlinedButton.icon(
                  onPressed: _guardando ? null : _elegirLimite,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    _limite == null
                        ? 'Fecha límite (opcional)'
                        : 'Pagar antes del ${fechaCorta(_limite!)}',
                  ),
                ),
                Text(
                  total != null && total > 0
                      ? 'A quién (${_elegidos.length}): cobrarás '
                            '${euros(total)} en total'
                      : 'A quién',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final m in widget.miembros)
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _elegidos.contains(m.usuarioId),
                          onChanged: _guardando
                              ? null
                              : (marcado) => setState(
                                  () => marcado == true
                                      ? _elegidos.add(m.usuarioId)
                                      : _elegidos.remove(m.usuarioId),
                                ),
                          title: Text(
                            m.nombre +
                                (m.usuarioId == widget.cuenta ? ' (tú)' : ''),
                          ),
                        ),
                      ),
                      if (_distintos && _elegidos.contains(m.usuarioId))
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: _importes[m.usuarioId],
                            enabled: !_guardando,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              suffixText: '€',
                              labelText: 'Importe de ${m.nombre}',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.never,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                    ],
                  ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _enviar,
          child: const Text('Crear cobro'),
        ),
      ],
    );
  }
}
