import 'dart:async';

import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/partido/acta.dart';

class AgendaDePrueba implements ServicioAgenda {
  AgendaDePrueba([Iterable<Actividad> actividades = const []])
    : filas = {for (final actividad in actividades) actividad.id: actividad};

  final Map<String, Actividad> filas;
  final eventos = StreamController<EventoAgenda>.broadcast();
  final guardados = <Actividad>[];
  Completer<void>? espera, esperaLectura;
  Object? errorLectura, errorEscritura;
  int eliminaciones = 0;
  int lecturas = 0;
  final lecturasSueltas = <Set<String>>[];
  final participaciones = <(String, bool, String?)>[];
  final sustituciones = <String?>[];
  final movimientos = <(String, bool)>[];
  final actas = <(String, int, int, Map<String, Linea>)>[];
  final votos = <(String, String)>[];
  Object? errorActa;
  @override
  Future<Map<String, String>> plantilla(
    String cuenta,
    String temporada,
  ) async => {'ana': 'Ana', 'marcos': 'Marcos'};
  @override
  Future<void> participar(
    String cuenta,
    String temporada,
    String actividad,
    bool valor, {
    String? convocado,
    String? sustituye,
  }) async {
    participaciones.add((actividad, valor, convocado));
    sustituciones.add(sustituye);
  }

  @override
  Future<void> moverEnEspera(
    String cuenta,
    String temporada,
    String actividad,
    String jugador, {
    required bool subir,
  }) async {
    movimientos.add((jugador, subir));
  }

  @override
  Future<void> guardarActa(
    String cuenta,
    String temporada,
    String partido,
    int favor,
    int contra,
    Map<String, Linea> lineas,
  ) async {
    actas.add((partido, favor, contra, Map.of(lineas)));
    if (errorActa case final error?) throw error;
  }

  @override
  Future<void> votarMvp(
    String cuenta,
    String temporada,
    String partido,
    String votado,
  ) async {
    votos.add((partido, votado));
  }

  int renovaciones = 0;
  Object? errorEnlace;

  @override
  Future<Uri> enlaceCalendario(
    String cuenta,
    String temporada, {
    bool renovar = false,
  }) async {
    if (errorEnlace case final error?) throw error;
    if (renovar) renovaciones++;
    return Uri.https('demo.supabase.co', '/functions/v1/calendario', {
      't': 'token$renovaciones',
    });
  }

  @override
  Stream<EventoAgenda> vigilar(String cuenta, String temporada) {
    vigilancias++;
    return eventos.stream;
  }

  final lecturasDesde = <DateTime>[];

  /// Cuántas veces se ha suscrito una pantalla a los cambios.
  int vigilancias = 0;

  @override
  Future<List<Actividad>> listar(
    String cuenta,
    String temporada, {
    Set<String>? solo,
    DateTime? desdeDia,
  }) async {
    lecturas++;
    if (desdeDia != null) lecturasDesde.add(desdeDia);
    if (solo != null) lecturasSueltas.add(solo);
    if (errorLectura case final error?) throw error;
    final resultado =
        filas.values
            .where((a) => solo == null || solo.contains(a.id))
            .where(
              (a) =>
                  desdeDia == null ||
                  !a.fecha.isBefore(
                    DateTime(desdeDia.year, desdeDia.month, desdeDia.day),
                  ),
            )
            .toList()
          ..sort((a, b) {
            final dia = a.fecha.compareTo(b.fecha);
            return dia != 0 ? dia : a.inicio.compareTo(b.inicio);
          });
    await esperaLectura?.future;
    return resultado;
  }

  @override
  Future<void> guardar(
    String cuenta,
    String temporada,
    Actividad actividad, {
    required bool editar,
  }) async {
    guardados.add(actividad);
    await espera?.future;
    if (errorEscritura case final error?) throw error;
    filas[actividad.id] = actividad;
  }

  @override
  Future<void> eliminar(String cuenta, String temporada, String id) async {
    eliminaciones++;
    filas.remove(id);
  }
}
