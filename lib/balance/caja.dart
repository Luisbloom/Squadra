import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

class BloqueCaja extends StatelessWidget {
  const BloqueCaja({super.key, required this.caja, required this.salidas});

  final EstadoCaja caja;
  final List<SalidaCaja> salidas;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const TituloHoja(
        'Caja del equipo',
        nota: 'Cobros confirmados y salidas registradas.',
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
                        ? ' · Pendiente de confirmación'
                        : s.confirmada
                        ? ' · Recibido'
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
