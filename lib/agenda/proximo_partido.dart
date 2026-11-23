import 'package:squadra/agenda/actividad.dart';

/// La actividad que toca ahora: el próximo partido si lo hay; si no, la
/// siguiente actividad. `null` si ya no queda ninguna.
Actividad? proximaActividad(List<Actividad> actividades, DateTime ahora) {
  DateTime momento(Actividad a) {
    final partes = a.inicio.split(':');
    return DateTime(
      a.fecha.year,
      a.fecha.month,
      a.fecha.day,
      int.parse(partes[0]) % 24,
      int.parse(partes[1]),
    );
  }

  final pendientes =
      actividades.where((a) => !momento(a).isBefore(ahora)).toList()
        ..sort((a, b) => momento(a).compareTo(momento(b)));
  return pendientes
          .where((a) => a.categoria == CategoriaActividad.partido)
          .firstOrNull ??
      pendientes.firstOrNull;
}

/// «Hoy», «Mañana» o «Faltan 5 días».
String cuentaAtras(DateTime fecha, DateTime ahora) {
  final dias = DateTime(
    fecha.year,
    fecha.month,
    fecha.day,
  ).difference(DateTime(ahora.year, ahora.month, ahora.day)).inDays;
  return switch (dias) {
    <= 0 => 'Hoy',
    1 => 'Mañana',
    _ => 'Faltan $dias días',
  };
}
