String mostrarFecha(DateTime? fecha) => fecha == null
    ? ''
    : '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year.toString().padLeft(4, '0')}';

DateTime? leerFecha(String valor) {
  final partes = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$')
      .firstMatch(valor.trim());
  if (partes == null) return null;
  final dia = int.parse(partes[1]!);
  final mes = int.parse(partes[2]!);
  final ano = int.parse(partes[3]!);
  final fecha = DateTime(ano, mes, dia);
  return ano > 0 && fecha.day == dia && fecha.month == mes ? fecha : null;
}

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

/// «23 nov 2026», como se lee en español.
String fechaCorta(DateTime fecha) =>
    '${fecha.day} ${_meses[fecha.month - 1]} ${fecha.year}';
