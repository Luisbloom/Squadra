/// Lógica de importes sin interfaz. Todo se calcula en céntimos enteros.
library;

/// Reparte [total] entre [personas]. Los céntimos que sobran van de uno en
/// uno a los primeros, en el orden en que se seleccionaron. Igual que
/// `privado.guardar_gasto` en la base de datos.
List<int> repartirIgual(int total, int personas) {
  if (personas <= 0) return const [];
  final base = total ~/ personas, resto = total % personas;
  return [for (var i = 0; i < personas; i++) base + (i < resto ? 1 : 0)];
}

/// Motivo por el que un reparto no se puede guardar, o `null` si cuadra.
String? validarReparto(int total, List<int?> importes) {
  if (total <= 0) return 'El importe debe ser positivo.';
  if (importes.isEmpty) return 'Selecciona al menos un participante.';
  if (importes.any((importe) => importe == null || importe < 0)) {
    return 'Escribe el importe de cada participante.';
  }
  final suma = importes.fold<int>(0, (a, b) => a + b!);
  if (suma != total) {
    return 'El reparto suma ${euros(suma)} y el gasto es de ${euros(total)}.';
  }
  return null;
}

/// Lee «10», «10,5», «10,50» o «10.50» como céntimos. Rechaza más de dos
/// decimales, signos y separadores de miles.
int? leerEuros(String texto) {
  final limpio = texto.replaceAll('€', '').trim();
  final partes = RegExp(r'^(\d{1,7})(?:[.,](\d{1,2}))?$').firstMatch(limpio);
  if (partes == null) return null;
  final decimales = (partes[2] ?? '').padRight(2, '0');
  return int.parse(partes[1]!) * 100 + int.parse(decimales);
}

/// «1.234,56 €», con el signo menos tipográfico en los negativos.
String euros(int centimos, {bool signo = false}) {
  final valor = centimos.abs();
  final enteros = (valor ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '.',
  );
  final texto = '$enteros,${(valor % 100).toString().padLeft(2, '0')} €';
  if (centimos < 0) return '−$texto';
  return signo && centimos > 0 ? '+$texto' : texto;
}

/// Texto del campo de importe para editar: «10,50», sin símbolo.
String eurosEditables(int centimos) =>
    '${centimos ~/ 100},${(centimos % 100).toString().padLeft(2, '0')}';
