import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Colores de serie validados contra la superficie oscura (dataviz: banda de
/// luminosidad, daltonismo y contraste). El dorado es más oscuro que el de las
/// acciones porque aquel queda fuera de la banda.
const serieOro = Color(0xFFBE9226);
const serieAzul = TemaSquadra.colorAgenda;

const _meses = [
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
String nombreMes(DateTime m) => _meses[m.month - 1];

const _ejes = TextStyle(fontSize: 11, color: TemaSquadra.tenue);
const _rejilla = Color(0xFF2A2E36);

/// Caja del panel con título, nota y acción opcional.
class TarjetaPanel extends StatelessWidget {
  const TarjetaPanel({
    super.key,
    required this.titulo,
    required this.child,
    this.nota,
    this.accion,
    this.relleno = const EdgeInsets.all(16),
  });
  final String titulo;
  final String? nota;
  final Widget? accion;
  final Widget child;
  final EdgeInsets relleno;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: TemaSquadra.superficie,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: TemaSquadra.borde),
    ),
    padding: relleno,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  if (nota != null)
                    Text(
                      nota!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TemaSquadra.tenue,
                      ),
                    ),
                ],
              ),
            ),
            ?accion,
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Cifra destacada con su variación frente al mes anterior.
class CifraAdmin extends StatelessWidget {
  const CifraAdmin({
    super.key,
    required this.icono,
    required this.valor,
    required this.etiqueta,
    this.actual,
    this.anterior,
  });
  final IconData icono;
  final String valor, etiqueta;
  final num? actual, anterior;

  @override
  Widget build(BuildContext context) {
    Widget? variacion;
    if (actual != null && anterior != null) {
      final sube = actual! > anterior!;
      final igual = actual == anterior;
      final texto = anterior == 0
          ? (actual == 0 ? '0 %' : 'nuevo')
          : '${sube ? '+' : ''}${((actual! - anterior!) / anterior! * 100).round()} %';
      final color = igual
          ? TemaSquadra.tenue
          : sube
          ? TemaSquadra.destacado
          : TemaSquadra.negativo;
      variacion = Tooltip(
        message: 'Este mes frente al anterior',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                igual
                    ? Icons.arrow_forward
                    : sube
                    ? Icons.arrow_upward
                    : Icons.arrow_downward,
                size: 12,
                color: color,
              ),
              Text(
                texto,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TemaSquadra.superficie,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TemaSquadra.borde),
      ),
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: TemaSquadra.elevada,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icono, color: TemaSquadra.accion, size: 20),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Flexible(
                      child: Text(
                        valor,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          fontFeatures: TemaSquadra.cifras,
                        ),
                      ),
                    ),
                    ?variacion,
                  ],
                ),
                Text(
                  etiqueta,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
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
}

typedef SerieMes = ({String nombre, Color color, List<dynamic> puntos});

/// Leyenda: siempre que hay dos series o más, para no depender del color.
class Leyenda extends StatelessWidget {
  const Leyenda(this.elementos, {super.key});
  final List<(String, Color)> elementos;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    children: [
      for (final (nombre, color) in elementos)
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(nombre, style: const TextStyle(fontSize: 12)),
          ],
        ),
    ],
  );
}

/// Techo redondo del eje, nunca menor que 4 para que las cuatro marcas de un
/// recuento sean enteras y distintas.
double _techo(num maximo) {
  if (maximo <= 4) return 4;
  final bruto = maximo / 4;
  final escala = math.pow(10, (math.log(bruto) / math.ln10).floor());
  final paso = [
    1,
    2,
    5,
    10,
  ].map((f) => f * escala).firstWhere((p) => p >= bruto);
  return (paso * 4).toDouble();
}

/// Áreas por mes con eje común (mismas unidades), cruz al pasar el ratón y
/// tooltip con todas las series.
class GraficaArea extends StatelessWidget {
  const GraficaArea({
    super.key,
    required this.series,
    required this.formato,
    this.alto = 240,
  });
  final List<SerieMes> series;
  final String Function(num) formato;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final meses = [
      for (final p in series.first.puntos) DateTime.parse(p['mes'] as String),
    ];
    final maximo = series
        .expand((s) => s.puntos.map((p) => p['valor'] as num))
        .fold<num>(0, math.max);
    final techo = _techo(maximo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (series.length > 1) ...[
          Leyenda([for (final s in series) (s.nombre, s.color)]),
          const SizedBox(height: 12),
        ],
        Semantics(
          label: [
            for (final s in series)
              '${s.nombre}: ${[for (final (i, p) in s.puntos.indexed) '${nombreMes(meses[i])} ${formato(p['valor'] as num)}'].join(', ')}',
          ].join('. '),
          excludeSemantics: true,
          child: SizedBox(
            height: alto,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: techo,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: techo / 4,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: _rejilla, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 64,
                      interval: techo / 4,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(formato(v), style: _ejes),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 24,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(nombreMes(meses[v.toInt()]), style: _ejes),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  getTouchedSpotIndicator: (barra, indices) => [
                    for (final _ in indices)
                      TouchedSpotIndicatorData(
                        const FlLine(
                          color: TemaSquadra.control,
                          strokeWidth: 1,
                        ),
                        FlDotData(
                          getDotPainter: (_, _, b, _) => FlDotCirclePainter(
                            radius: 4,
                            color: b.color ?? serieOro,
                            strokeWidth: 2,
                            strokeColor: TemaSquadra.superficie,
                          ),
                        ),
                      ),
                  ],
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => TemaSquadra.elevada,
                    fitInsideHorizontally: true,
                    getTooltipItems: (puntos) => [
                      for (final (i, p) in puntos.indexed)
                        LineTooltipItem(
                          '${i == 0 ? '${nombreMes(meses[p.x.toInt()])} ${meses[p.x.toInt()].year}\n' : ''}'
                          '${series[p.barIndex].nombre}: ${formato(p.y)}',
                          const TextStyle(
                            color: TemaSquadra.tinta,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  for (final s in series)
                    LineChartBarData(
                      spots: [
                        for (final (i, p) in s.puntos.indexed)
                          FlSpot(i.toDouble(), (p['valor'] as num).toDouble()),
                      ],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: s.color,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            s.color.withValues(alpha: .28),
                            s.color.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Columnas de una sola serie con tooltip por columna.
class GraficaColumnas extends StatelessWidget {
  const GraficaColumnas({
    super.key,
    required this.valores,
    required this.formato,
    this.color = serieOro,
    this.alto = 220,
  });
  final List<(String, num)> valores;
  final String Function(num) formato;
  final Color color;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final techo = _techo(valores.map((v) => v.$2).fold<num>(0, math.max));
    return Semantics(
      label: valores.map((v) => '${v.$1} ${formato(v.$2)}').join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: alto,
        child: BarChart(
          BarChartData(
            maxY: techo,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: techo / 4,
              getDrawingHorizontalLine: (_) =>
                  const FlLine(color: _rejilla, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  interval: techo / 4,
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(formato(v), style: _ejes),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(valores[v.toInt()].$1, style: _ejes),
                  ),
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => TemaSquadra.elevada,
                getTooltipItem: (grupo, _, barra, _) => BarTooltipItem(
                  '${valores[grupo.x].$1}: ${formato(barra.toY)}',
                  const TextStyle(color: TemaSquadra.tinta, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (final (i, (_, valor)) in valores.indexed)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: valor.toDouble(),
                      color: color,
                      width: 22,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reparto en barras horizontales, con nombre y valor escritos.
class BarrasReparto extends StatelessWidget {
  const BarrasReparto({
    super.key,
    required this.valores,
    required this.formato,
    this.nombres = const {},
    this.color = serieOro,
  });
  final Map<String, dynamic> valores;
  final String Function(num) formato;
  final Map<String, String> nombres;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final filas = valores.entries.map((e) => (e.key, e.value as num)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final maximo = filas.isEmpty ? 0 : filas.first.$2;
    if (filas.isEmpty) {
      return const Text(
        'Sin datos todavía.',
        style: TextStyle(color: TemaSquadra.tenue),
      );
    }
    return Column(
      children: [
        for (final (clave, valor) in filas)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              spacing: 10,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    nombres[clave] ?? clave,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: TemaSquadra.elevada,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: maximo == 0
                            ? 0
                            : (valor / maximo).clamp(0.02, 1).toDouble(),
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    formato(valor),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFeatures: TemaSquadra.cifras,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
