enum CategoriaGasto {
  alquilerPista('alquiler_pista', 'Alquiler de pista'),
  inscripcion('inscripcion', 'Inscripción'),
  arbitraje('arbitraje', 'Arbitraje'),
  equipaciones('equipaciones', 'Equipaciones'),
  balones('balones', 'Balones'),
  transporte('transporte', 'Transporte'),
  otros('otros', 'Otros');

  const CategoriaGasto(this.clave, this.etiqueta);
  final String clave, etiqueta;

  static CategoriaGasto deClave(String clave) =>
      values.firstWhere((c) => c.clave == clave);
}

/// Lo que corresponde a una persona, en el orden en que se seleccionó.
typedef Parte = ({String usuarioId, int importe});

class Gasto {
  const Gasto({
    required this.id,
    required this.autorId,
    required this.pagadorId,
    required this.concepto,
    required this.importe,
    required this.fecha,
    required this.categoria,
    required this.personalizado,
    required this.partes,
  });

  final String id, autorId, pagadorId, concepto;

  /// Céntimos.
  final int importe;
  final DateTime fecha;
  final CategoriaGasto categoria;
  final bool personalizado;
  final List<Parte> partes;
}

/// Un pago ya hecho entre dos miembros para saldar cuentas. Céntimos.
typedef Transferencia = ({
  String id,
  String de,
  String a,
  int importe,
  DateTime fecha,
});

/// Lo que un miembro debe de una cuota. Céntimos; [pagado] es null si no ha
/// pagado.
typedef CargoCuota = ({String usuarioId, int importe, DateTime? pagado});

/// Una cantidad que el responsable pide a varios miembros. El jugador solo
/// recibe su propio cargo; el responsable, todos.
typedef Cuota = ({
  String id,
  String concepto,
  DateTime creada,
  List<CargoCuota> cargos,
});
