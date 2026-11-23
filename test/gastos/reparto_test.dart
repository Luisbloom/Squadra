import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/gastos/reparto.dart';

void main() {
  test('10,00 € entre tres: el céntimo sobrante va al primero elegido', () {
    expect(repartirIgual(1000, 3), [334, 333, 333]);
    expect(repartirIgual(1000, 3).fold(0, (a, b) => a + b), 1000);
  });

  test(
    'reparte varios céntimos sobrantes en orden y suma siempre el total',
    () {
      expect(repartirIgual(1002, 4), [251, 251, 250, 250]);
      for (var total = 1; total < 500; total += 7) {
        for (var personas = 1; personas <= 7; personas++) {
          final partes = repartirIgual(total, personas);
          expect(partes.fold(0, (a, b) => a + b), total);
          expect(
            partes.reduce((a, b) => a > b ? a : b) -
                partes.reduce((a, b) => a < b ? a : b),
            lessThanOrEqualTo(1),
          );
        }
      }
      expect(repartirIgual(1000, 0), isEmpty);
    },
  );

  test('rechaza 19,99 € repartidos sobre un gasto de 20,00 €', () {
    expect(
      validarReparto(2000, [1000, 999]),
      'El reparto suma 19,99 € y el gasto es de 20,00 €.',
    );
    expect(validarReparto(2000, [1000, 1000]), isNull);
  });

  test(
    'rechaza importes vacíos, negativos, sin participantes o total cero',
    () {
      expect(validarReparto(1000, [1000, null]), isNotNull);
      expect(validarReparto(1000, [1100, -100]), isNotNull);
      expect(validarReparto(1000, []), 'Selecciona al menos un participante.');
      expect(validarReparto(0, [0]), 'El importe debe ser positivo.');
    },
  );

  test('lee importes en formato español y rechaza los ambiguos', () {
    expect(leerEuros('10'), 1000);
    expect(leerEuros('10,5'), 1050);
    expect(leerEuros('10,50 €'), 1050);
    expect(leerEuros('3.34'), 334);
    expect(leerEuros('0,01'), 1);
    expect(leerEuros('10,505'), isNull);
    expect(leerEuros('-5'), isNull);
    expect(leerEuros('1.234,56'), isNull);
    expect(leerEuros(''), isNull);
  });

  test('muestra importes y saldos en formato español', () {
    expect(euros(334), '3,34 €');
    expect(euros(15000), '150,00 €');
    expect(euros(123456), '1.234,56 €');
    expect(euros(8000, signo: true), '+80,00 €');
    expect(euros(-2500, signo: true), '−25,00 €');
    expect(euros(0, signo: true), '0,00 €');
    expect(eurosEditables(1050), '10,50');
  });
}
