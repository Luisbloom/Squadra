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
    this.revision = 0,
  });

  final String id, autorId, pagadorId, concepto;

  /// Céntimos.
  final int importe;
  final DateTime fecha;
  final CategoriaGasto categoria;
  final bool personalizado;
  final List<Parte> partes;
  final int revision;
}

typedef RectificacionGasto = ({String actor, DateTime fecha, Gasto anterior});

enum MetodoPago {
  bizum('Bizum'),
  efectivo('Efectivo'),
  transferencia('Transferencia'),
  tarjeta('Tarjeta');

  const MetodoPago(this.etiqueta);
  final String etiqueta;
}

enum EstadoPago {
  pendiente('Pendiente de confirmar'),
  confirmado('Confirmado'),
  rechazado('Rechazado'),
  cancelado('Cancelado'),
  anulado('Anulado');

  const EstadoPago(this.etiqueta);
  final String etiqueta;
}

/// Un pago de [de] a otro miembro ([a]) o a la caja del equipo ([a] null, y
/// entonces paga el cargo de la cuota [cuota]). Solo cuenta si está
/// confirmado. Céntimos.
typedef Pago = ({
  String id,
  String de,
  String? a,
  String? cuota,
  int importe,
  MetodoPago metodo,
  EstadoPago estado,
  String registradoPor,
  DateTime fecha,
});

/// Lo que un miembro debe de una cuota, en céntimos. Se paga entero con un
/// solo pago a la caja.
typedef CargoCuota = ({String usuarioId, int importe});

/// Una cantidad que el responsable pide a varios miembros. El jugador solo
/// recibe su propio cargo; el responsable, todos.
typedef Cuota = ({
  String id,
  String concepto,
  DateTime creada,
  DateTime? fechaLimite,
  List<CargoCuota> cargos,

  /// Cobro de lo que se debe por los gastos: sus pagos cuentan en el balance.
  bool deSaldo,
});

/// El dinero de la caja del equipo, en céntimos. Lo que hay es lo cobrado
/// menos lo gastado (incluidas las devoluciones).
typedef EstadoCaja = ({int ingresos, int salidas, int porCobrar});

/// Dinero que sale de la caja: un gasto del equipo o, si tiene
/// [beneficiario], una devolución a ese miembro, que cuenta cuando él la
/// confirma. Céntimos.
typedef SalidaCaja = ({
  String id,
  String concepto,
  int importe,
  DateTime fecha,
  CategoriaGasto categoria,
  bool anulada,
  String? beneficiario,
  bool confirmada,
});

/// El pago que cuenta para el cargo de [usuario] en [cuota]: el confirmado o
/// el que espera confirmación. Null si aún no ha pagado.
Pago? pagoDelCargo(List<Pago> pagos, String cuota, String usuario) => pagos
    .where(
      (p) =>
          p.cuota == cuota &&
          p.de == usuario &&
          (p.estado == EstadoPago.confirmado ||
              p.estado == EstadoPago.pendiente),
    )
    .firstOrNull;

/// Vencida: tiene fecha límite, ya pasó y el cargo sigue sin pagar.
bool cuotaVencida(Cuota cuota, Pago? pago, DateTime hoy) =>
    cuota.fechaLimite != null &&
    pago?.estado != EstadoPago.confirmado &&
    DateTime(hoy.year, hoy.month, hoy.day).isAfter(cuota.fechaLimite!);
