import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Las cuotas que pide el responsable. Él marca quién le ha pagado; cada
/// jugador ve solo lo suyo y si lo tiene pendiente.
class BloqueCuotas extends StatelessWidget {
  const BloqueCuotas({
    super.key,
    required this.cuenta,
    required this.cuotas,
    required this.miembros,
    required this.esResponsable,
    required this.alNueva,
    required this.alMarcar,
    required this.alEliminar,
  });

  final String cuenta;
  final List<Cuota> cuotas;
  final List<MiembroEquipo> miembros;
  final bool esResponsable;

  /// Null cuando no se puede cambiar nada (archivada o enviando).
  final VoidCallback? alNueva;
  final void Function(Cuota, CargoCuota, bool)? alMarcar;
  final ValueChanged<Cuota>? alEliminar;

  String _nombre(String id) =>
      miembros.where((m) => m.usuarioId == id).firstOrNull?.nombre ??
      'Antiguo miembro';

  @override
  Widget build(BuildContext context) {
    if (!esResponsable && cuotas.isEmpty) return const SizedBox.shrink();
    final responsable = miembros
        .where((m) => m.cargo == 'responsable')
        .firstOrNull
        ?.nombre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        TituloHoja(
          esResponsable ? 'Cuotas' : 'Tus cuotas',
          nota: esResponsable
              ? 'Marca quién te ha pagado. Cada uno paga solo lo suyo.'
              : 'Págaselas a ${responsable ?? 'el responsable'}, que las '
                    'marcará como pagadas.',
          tamano: 24,
        ),
        if (esResponsable)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: alNueva,
              icon: const Icon(Icons.add),
              label: const Text('Nueva cuota'),
            ),
          ),
        if (cuotas.isEmpty)
          const Text('Aún no hay cuotas. Crea la primera con «Nueva cuota».'),
        for (final cuota in cuotas)
          esResponsable ? _cuotaResponsable(context, cuota) : _tuCuota(cuota),
      ],
    );
  }

  Widget _cuotaResponsable(BuildContext context, Cuota cuota) {
    final pagados = cuota.cargos.where((c) => c.pagado != null);
    final cobrado = pagados.fold(0, (s, c) => s + c.importe);
    final total = cuota.cargos.fold(0, (s, c) => s + c.importe);
    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cuota.concepto,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'Cobrado ${euros(cobrado)} de ${euros(total)} · '
                      '${pagados.length} de ${cuota.cargos.length} han pagado',
                      style: const TextStyle(color: TemaSquadra.tenue),
                    ),
                  ],
                ),
              ),
              if (pagados.isEmpty)
                IconButton(
                  onPressed: alEliminar == null
                      ? null
                      : () => alEliminar!(cuota),
                  tooltip: 'Eliminar la cuota «${cuota.concepto}»',
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          for (final cargo
              in [...cuota.cargos]..sort(
                (a, b) => _nombre(a.usuarioId).compareTo(_nombre(b.usuarioId)),
              ))
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: cargo.pagado != null,
              onChanged: alMarcar == null
                  ? null
                  : (marcado) => alMarcar!(cuota, cargo, marcado ?? false),
              title: Text(
                _nombre(cargo.usuarioId) +
                    (cargo.usuarioId == cuenta ? ' (tú)' : ''),
              ),
              subtitle: Text(
                cargo.pagado == null
                    ? '${euros(cargo.importe)} · pendiente'
                    : '${euros(cargo.importe)} · pagado el '
                          '${fechaCorta(cargo.pagado!)}',
              ),
            ),
        ],
      ),
    );
  }

  Widget _tuCuota(Cuota cuota) {
    final cargo = cuota.cargos.firstWhere(
      (c) => c.usuarioId == cuenta,
      orElse: () => cuota.cargos.first,
    );
    final pagado = cargo.pagado;
    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cuota.concepto,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                pagado == null
                    ? 'Pendiente'
                    : 'Pagado el ${fechaCorta(pagado)}',
                style: TextStyle(
                  color: pagado == null
                      ? TemaSquadra.negativo
                      : TemaSquadra.tenue,
                ),
              ),
            ],
          ),
        ),
        Text(
          euros(cargo.importe),
          style: const TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: 22,
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
      ],
    );
  }
}

/// Ventana para pedir una cuota: concepto, importe igual para todos y a quién.
/// [guardar] lanza un [ErrorCuenta] si no se pudo; la ventana sigue abierta
/// con lo escrito.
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
    int importe,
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
  // Por defecto, todos menos quien la pide.
  late final _elegidos = {
    for (final m in widget.miembros)
      if (m.usuarioId != widget.cuenta) m.usuarioId,
  };
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _concepto.dispose();
    _importe.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_formulario.currentState!.validate()) return;
    if (_elegidos.isEmpty) {
      setState(() => _error = 'Elige al menos un miembro.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(_id, _concepto.text.trim(), [
        for (final m in widget.miembros)
          if (_elegidos.contains(m.usuarioId)) m.usuarioId,
      ], leerEuros(_importe.text)!);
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
    final importe = leerEuros(_importe.text);
    return AlertDialog(
      title: const Text('Nueva cuota'),
      content: SizedBox(
        width: 420,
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
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Concepto',
                    hintText: 'Cuota de diciembre',
                  ),
                  validator: (valor) => (valor ?? '').trim().isEmpty
                      ? 'Escribe el concepto de la cuota.'
                      : null,
                ),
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
                    if (total == null) return 'Escribe un importe como 15,00.';
                    if (total <= 0) return 'El importe debe ser positivo.';
                    return null;
                  },
                ),
                Text(
                  importe != null && importe > 0 && _elegidos.isNotEmpty
                      ? 'A quién (${_elegidos.length}): cobrarás '
                            '${euros(importe * _elegidos.length)} en total'
                      : 'A quién',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final m in widget.miembros)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _elegidos.contains(m.usuarioId),
                    onChanged: _guardando
                        ? null
                        : (marcado) => setState(
                            () => marcado == true
                                ? _elegidos.add(m.usuarioId)
                                : _elegidos.remove(m.usuarioId),
                          ),
                    title: Text(
                      m.nombre + (m.usuarioId == widget.cuenta ? ' (tú)' : ''),
                    ),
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
          child: const Text('Crear cuota'),
        ),
      ],
    );
  }
}
