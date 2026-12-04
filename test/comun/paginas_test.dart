import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/comun/paginas.dart';

void main() {
  Future<List<int>> Function(int, int) tabla(int filas, List<String> pedidas) =>
      (desde, hasta) async {
        pedidas.add('$desde-$hasta');
        return [for (var i = desde; i <= hasta && i < filas; i++) i];
      };

  test('lee todas las páginas hasta una incompleta', () async {
    final pedidas = <String>[];
    final filas = await leerTodo(tabla(1201, pedidas), limite: 500);
    expect(filas, List.generate(1201, (i) => i));
    expect(pedidas, ['0-499', '500-999', '1000-1499']);
  });

  test('con un múltiplo exacto pide una página vacía y para', () async {
    final pedidas = <String>[];
    expect(await leerTodo(tabla(1000, pedidas), limite: 500), hasLength(1000));
    expect(pedidas, ['0-499', '500-999', '1000-1499']);
  });

  test('una tabla vacía devuelve una lista vacía', () async {
    expect(await leerTodo(tabla(0, []), limite: 500), isEmpty);
  });
}
