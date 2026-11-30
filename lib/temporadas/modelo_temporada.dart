import 'dart:typed_data';

class DatosTemporada {
  const DatosTemporada({
    required this.nombre,
    required this.equipo,
    required this.sede,
    required this.inicio,
    required this.fin,
    this.descripcion,
  });

  final String nombre;
  final String equipo;
  final String sede;
  final DateTime inicio;
  final DateTime fin;
  final String? descripcion;
}

class Temporada {
  const Temporada({
    required this.id,
    required this.datos,
    required this.cargo,
    required this.archivada,
    this.escudo,
  });

  final String id;
  final DatosTemporada datos;
  final String cargo;
  final bool archivada;
  final Uint8List? escudo;

  bool get esResponsable => cargo == 'responsable';

  /// Propietario y editores crean contenido mientras no esté archivada.
  bool get puedeEscribir =>
      !archivada &&
      const {'responsable', 'capitan', 'entrenador'}.contains(cargo);

  /// Editar o borrar: el responsable cualquier elemento; el editor, los suyos.
  bool puedeModificar(String cuenta, String autorId) =>
      puedeEscribir && (esResponsable || autorId == cuenta);
  String get nombreRol => nombreRolEquipo(cargo);
  String get nombreCargo => nombreCargoEquipo(cargo);
}

String nombreRolEquipo(String cargo) => switch (cargo) {
  'responsable' => 'Propietario',
  'capitan' || 'entrenador' => 'Editor',
  _ => 'Lector',
};
String nombreCargoEquipo(String cargo) => switch (cargo) {
  'responsable' => 'Responsable',
  'capitan' => 'Capitán',
  'entrenador' => 'Entrenador',
  'jugador' => 'Jugador',
  _ => cargo,
};
