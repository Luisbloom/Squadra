import 'package:squadra/partido/acta.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

enum CategoriaActividad {
  entrenamiento('Entrenamiento'),
  partido('Partido'),
  reunion('Reunión'),
  desplazamiento('Desplazamiento');

  const CategoriaActividad(this.etiqueta);
  final String etiqueta;
}

class Actividad {
  const Actividad({
    required this.id,
    required this.autorId,
    required this.titulo,
    required this.fecha,
    required this.inicio,
    required this.categoria,
    this.respuestas = const {},
    this.convocados = const {},
    this.espera = const [],
    this.acta,
    this.mvp = const [],
    this.miVoto,
    this.titulares = const {},
    this.fin,
    this.convocatoria,
    this.pabellon,
    this.direccion,
    this.equipamiento,
    this.notas,
  });

  final Map<String, bool> respuestas;
  final Set<String> convocados;
  // En orden: el primero entra cuando quede una plaza libre.
  final List<String> espera;
  final Acta? acta;
  // Vacío hasta que cierra la votación; con empate, varios.
  final List<String> mvp;
  final String? miVoto;
  final Map<String, String> titulares;
  final String id, autorId, titulo, inicio;
  final DateTime fecha;
  final CategoriaActividad categoria;
  final String? fin, convocatoria, pabellon, direccion, equipamiento, notas;
}

bool puedeCrearActividad(Temporada temporada) => temporada.puedeEscribir;

bool puedeModificarActividad(
  Temporada temporada,
  String cuenta,
  Actividad actividad,
) => temporada.puedeModificar(cuenta, actividad.autorId);

// PostgreSQL devuelve horas locales, con segundos y fracciones opcionales.
// Conservamos la precisión del valor al volver a editar la actividad.
String? normalizarHora(String texto) {
  if (RegExp(r'^24:00(:00(\.0{1,6})?)?$').hasMatch(texto.trim())) {
    return '24:00';
  }
  final valor = RegExp(
    r'^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d)(?:\.(\d{1,6}))?)?$',
  ).firstMatch(texto.trim());
  if (valor == null) return null;
  final minutos = '${valor[1]!.padLeft(2, '0')}:${valor[2]}';
  final segundos = valor[3] ?? '00';
  final fraccion = (valor[4] ?? '').replaceFirst(RegExp(r'0+$'), '');
  if (fraccion.isNotEmpty) return '$minutos:$segundos.$fraccion';
  return segundos == '00' ? minutos : '$minutos:$segundos';
}

DateTime diaDeTemporada(Temporada temporada) {
  final hoy = DateTime.now();
  final dia = DateTime(hoy.year, hoy.month, hoy.day);
  if (dia.isBefore(temporada.datos.inicio)) return temporada.datos.inicio;
  if (dia.isAfter(temporada.datos.fin)) return temporada.datos.fin;
  return dia;
}
