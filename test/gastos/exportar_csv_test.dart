import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/gastos/exportar_csv.dart';
import 'package:squadra/gastos/gasto.dart';

Gasto _gasto(
  String id,
  String concepto,
  int importe,
  String pagador,
  List<Parte> partes,
) => Gasto(
  id: id,
  autorId: pagador,
  pagadorId: pagador,
  concepto: concepto,
  importe: importe,
  fecha: DateTime(2026, 11, 3),
  categoria: CategoriaGasto.otros,
  personalizado: false,
  partes: partes,
);

void main() {
  const nombres = {'ana': 'Ana', 'marcos': 'Marcos', 'lucia': 'Lucía'};

  test('ejemplo de Lisboa: una fila por participante y saldos +80/−25/−55', () {
    final csv = gastosCsv([
      _gasto('a', 'Alojamiento', 12000, 'ana', [
        (usuarioId: 'ana', importe: 4000),
        (usuarioId: 'marcos', importe: 4000),
        (usuarioId: 'lucia', importe: 4000),
      ]),
      _gasto('t', 'Transporte', 3000, 'marcos', [
        (usuarioId: 'marcos', importe: 1500),
        (usuarioId: 'lucia', importe: 1500),
      ]),
    ], nombres);
    final lineas = csv.split('\r\n');

    expect(lineas.first, startsWith('Fecha;Concepto;'));
    expect(
      lineas,
      contains(
        '03/11/2026;Alojamiento;Otros;120,00;Ana;A partes iguales;Lucía;40,00',
      ),
    );
    expect(lineas.where((l) => l.contains(';Transporte;')), hasLength(2));
    expect(
      lineas,
      containsAll([
        'Ana;120,00;40,00;80,00;Debe recibir',
        'Marcos;30,00;55,00;-25,00;Debe aportar',
        'Lucía;0,00;55,00;-55,00;Debe aportar',
        'Total;150,00;150,00;0,00',
      ]),
    );
  });

  test(
    'miembros sin gastos salen «Al día» y los textos peligrosos se escapan',
    () {
      final csv = gastosCsv(
        [
          _gasto('x', '=HIPERVINCULO("x");"a"', 100, 'ana', [
            (usuarioId: 'ana', importe: 100),
          ]),
        ],
        nombres,
        miembros: ['ana', 'lucia'],
      );
      expect(csv, contains('"\'=HIPERVINCULO(""x"");""a"""'));
      expect(csv, contains('Lucía;0,00;0,00;0,00;Al día'));
    },
  );
}
