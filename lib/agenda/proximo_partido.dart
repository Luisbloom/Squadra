import 'package:squadra/agenda/actividad.dart';

DateTime _momento(Actividad actividad) {
  final dia = actividad.fecha.toIso8601String().split('T').first;
  return DateTime.parse('${dia}T${actividad.inicio}');
}

List<Actividad> _ordenadas(Iterable<Actividad> actividades) =>
    actividades.toList()..sort((a, b) {
      final orden = _momento(a).compareTo(_momento(b));
      return orden == 0 ? a.id.compareTo(b.id) : orden;
    });

Actividad? partidoParaAlineacion(
  List<Actividad> actividades,
  DateTime ahora, {
  bool incluirAnterior = false,
}) {
  final partidos = _ordenadas(
    actividades.where((a) => a.categoria == CategoriaActividad.partido),
  );
  final proximo = partidos
      .where((a) => !_momento(a).isBefore(ahora))
      .firstOrNull;
  if (!incluirAnterior || (proximo != null && proximo.convocados.isNotEmpty)) {
    return proximo;
  }
  return partidos.reversed
      .where((a) => _momento(a).isBefore(ahora) && a.convocados.isNotEmpty)
      .firstOrNull;
}

/// La actividad que toca ahora: el próximo partido si lo hay; si no, la
/// siguiente actividad. `null` si ya no queda ninguna.
Actividad? proximaActividad(List<Actividad> actividades, DateTime ahora) {
  final pendientes = _ordenadas(
    actividades.where((a) => !_momento(a).isBefore(ahora)),
  );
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
