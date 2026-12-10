import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

const _meses = ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

/// Cifra destacada del panel.
class CifraAdmin extends StatelessWidget {
  const CifraAdmin(this.valor, this.etiqueta, {super.key});
  final String valor, etiqueta;

  @override
  Widget build(BuildContext context) => Container(
    width: 150,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: TemaSquadra.elevada,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: TemaSquadra.borde),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          valor,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        Text(
          etiqueta,
          style: const TextStyle(fontSize: 13, color: TemaSquadra.tenue),
        ),
      ],
    ),
  );
}

/// Columnas por mes (una serie, un color). Cada columna lleva su valor en un
/// tooltip y toda la serie va en la etiqueta de accesibilidad.
class ColumnasMes extends StatelessWidget {
  const ColumnasMes({
    super.key,
    required this.titulo,
    required this.serie,
    required this.formato,
  });
  final String titulo;

  /// Filas `{mes: 'aaaa-mm-dd', valor: n}` de `admin_estadisticas`.
  final List<dynamic> serie;
  final String Function(num) formato;

  @override
  Widget build(BuildContext context) {
    final puntos = [
      for (final f in serie)
        (DateTime.parse(f['mes'] as String), f['valor'] as num),
    ];
    final maximo = puntos.fold<num>(0, (m, p) => p.$2 > m ? p.$2 : m);
    String nombre(DateTime m) => '${m.month}/${m.year}';
    return Semantics(
      label:
          '$titulo: ${puntos.map((p) => '${nombre(p.$1)} ${formato(p.$2)}').join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            'Máximo ${formato(maximo)} · últimos 12 meses',
            style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (mes, valor) in puntos)
                  Expanded(
                    child: Tooltip(
                      message: '${nombre(mes)}: ${formato(valor)}',
                      child: Container(
                        // Zona de toque de toda la columna, no solo la barra.
                        color: Colors.transparent,
                        alignment: Alignment.bottomCenter,
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FractionallySizedBox(
                          heightFactor: maximo == 0
                              ? 0.01
                              : (valor / maximo).clamp(0.01, 1).toDouble(),
                          child: Container(
                            decoration: const BoxDecoration(
                              color: TemaSquadra.accion,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: TemaSquadra.borde),
          Row(
            children: [
              for (final (mes, _) in puntos)
                Expanded(
                  child: Text(
                    _meses[mes.month - 1],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: TemaSquadra.tenue,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reparto en barras horizontales, con nombre y valor escritos.
class BarrasReparto extends StatelessWidget {
  const BarrasReparto({
    super.key,
    required this.titulo,
    required this.valores,
    required this.formato,
    this.nombres = const {},
  });
  final String titulo;
  final Map<String, dynamic> valores;
  final String Function(num) formato;
  final Map<String, String> nombres;

  @override
  Widget build(BuildContext context) {
    final filas = valores.entries.map((e) => (e.key, e.value as num)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final maximo = filas.isEmpty ? 0 : filas.first.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (filas.isEmpty)
          const Text(
            'Sin datos todavía.',
            style: TextStyle(color: TemaSquadra.tenue),
          ),
        for (final (clave, valor) in filas)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              spacing: 8,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    nombres[clave] ?? clave,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: maximo == 0
                          ? 0.01
                          : (valor / maximo).clamp(0.01, 1).toDouble(),
                      child: Container(
                        height: 14,
                        decoration: const BoxDecoration(
                          color: TemaSquadra.accion,
                          borderRadius: BorderRadius.horizontal(
                            right: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 72,
                  child: Text(formato(valor), textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
