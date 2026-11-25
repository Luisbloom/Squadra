import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// El dinero del equipo: lo que hay, lo cobrado de las cuotas, lo gastado con
/// la caja y lo que falta por cobrar. Lo ve todo el equipo; solo el
/// responsable paga con ella.
class BloqueCaja extends StatelessWidget {
  const BloqueCaja({
    super.key,
    required this.caja,
    required this.salidas,
    required this.esResponsable,
    required this.alPagar,
    required this.alAnular,
  });

  final EstadoCaja caja;
  final List<SalidaCaja> salidas;
  final bool esResponsable;

  /// Null cuando no se puede cambiar nada.
  final VoidCallback? alPagar;
  final ValueChanged<SalidaCaja>? alAnular;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const TituloHoja(
        'Caja del equipo',
        nota:
            'El dinero de las cuotas. No se mezcla con los saldos entre '
            'compañeros.',
        tamano: 24,
      ),
      Wrap(
        spacing: 32,
        runSpacing: 12,
        children: [
          _Cifra('En caja', euros(caja.ingresos - caja.salidas), 'disponible'),
          _Cifra('Cobrado', euros(caja.ingresos), 'de las cuotas'),
          _Cifra('Gastado', euros(caja.salidas), 'pagado con la caja'),
          _Cifra('Por cobrar', euros(caja.porCobrar), 'de las cuotas'),
        ],
      ),
      if (esResponsable)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: alPagar,
            icon: const Icon(Icons.shopping_bag_outlined),
            label: const Text('Pagar con la caja'),
          ),
        ),
      for (final s in salidas)
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.concepto,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      decoration: s.anulada ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  Text(
                    '${s.categoria.etiqueta} · ${fechaCorta(s.fecha)}'
                    '${s.anulada
                        ? ' · Anulado'
                        : s.beneficiario != null && !s.confirmada
                        ? ' · Falta que lo confirme'
                        : ''}',
                    style: const TextStyle(color: TemaSquadra.tenue),
                  ),
                ],
              ),
            ),
            Text(
              '−${euros(s.importe)}',
              style: TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: 20,
                color: s.anulada ? TemaSquadra.tenue : TemaSquadra.negativo,
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
            if (esResponsable && !s.anulada && !s.confirmada)
              IconButton(
                onPressed: alAnular == null ? null : () => alAnular!(s),
                tooltip: 'Anular «${s.concepto}»',
                icon: const Icon(Icons.undo),
              ),
          ],
        ),
    ],
  );
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.etiqueta, this.valor, this.nota);
  final String etiqueta, valor, nota;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: textos.bodySmall),
        Text(
          valor,
          style: textos.headlineSmall?.copyWith(
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
        Text(nota, style: textos.bodySmall),
      ],
    );
  }
}

/// Ventana para pagar algo con la caja. [guardar] lanza un [ErrorCuenta] si
/// no se pudo (por ejemplo, no hay tanto dinero); la ventana sigue abierta.
class FormularioSalida extends StatefulWidget {
  const FormularioSalida({
    super.key,
    required this.disponible,
    required this.guardar,
  });

  final int disponible;
  final Future<void> Function(
    String id,
    String concepto,
    int importe,
    DateTime fecha,
    CategoriaGasto categoria,
  )
  guardar;

  @override
  State<FormularioSalida> createState() => _FormularioSalidaState();
}

class _FormularioSalidaState extends State<FormularioSalida> {
  final _formulario = GlobalKey<FormState>();
  final _id = nuevoIdentificador();
  final _concepto = TextEditingController();
  final _importe = TextEditingController();
  var _categoria = CategoriaGasto.arbitraje;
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
    setState(() {
      _guardando = true;
      _error = null;
    });
    final hoy = DateTime.now();
    try {
      await widget.guardar(
        _id,
        _concepto.text.trim(),
        leerEuros(_importe.text)!,
        DateTime(hoy.year, hoy.month, hoy.day),
        _categoria,
      );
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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Pagar con la caja'),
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
              Text('Hay ${euros(widget.disponible)} en la caja.'),
              TextFormField(
                controller: _concepto,
                enabled: !_guardando,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Concepto',
                  hintText: 'Árbitro de la jornada 5',
                ),
                validator: (valor) => (valor ?? '').trim().isEmpty
                    ? 'Escribe el concepto del gasto.'
                    : null,
              ),
              TextFormField(
                controller: _importe,
                enabled: !_guardando,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Importe',
                  suffixText: '€',
                  hintText: '0,00',
                ),
                validator: (valor) {
                  final importe = leerEuros(valor ?? '');
                  if (importe == null) return 'Escribe un importe como 30,00.';
                  if (importe <= 0) return 'El importe debe ser positivo.';
                  if (importe > widget.disponible) {
                    return 'No hay tanto dinero en la caja.';
                  }
                  return null;
                },
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tipo in CategoriaGasto.values)
                    ChoiceChip(
                      label: Text(tipo.etiqueta),
                      selected: _categoria == tipo,
                      onSelected: _guardando
                          ? null
                          : (_) => setState(() => _categoria = tipo),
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
        child: const Text('Pagar'),
      ),
    ],
  );
}
