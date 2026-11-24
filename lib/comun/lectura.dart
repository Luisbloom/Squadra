import 'package:flutter/material.dart';

/// Lo último que se leyó de cada [Lectura], por su clave. Vive mientras la app
/// está abierta; la clave lleva la cuenta, así que otra cuenta no lo ve.
final _ultimas = <Object, Object>{};

/// Como un FutureBuilder, pero al volver a leer (tras guardar, al cambiar de
/// sección o al recrearse el panel) sigue enseñando lo último que leyó, con una
/// barra fina encima, en vez de vaciar la pantalla con un indicador de carga.
class Lectura<T extends Object> extends StatefulWidget {
  const Lectura({
    super.key,
    required this.clave,
    required this.futuro,
    required this.cargando,
    required this.error,
    required this.datos,
  });

  /// Identifica qué se lee: el tipo de datos, la cuenta y la temporada.
  final Object clave;
  final Future<T> futuro;
  final Widget cargando;
  final Widget Function(Object error) error;
  final Widget Function(T datos) datos;

  @override
  State<Lectura<T>> createState() => _LecturaState<T>();
}

class _LecturaState<T extends Object> extends State<Lectura<T>> {
  late T? _datos = _ultimas[widget.clave] as T?;
  Object? _error;
  bool _leyendo = false;

  @override
  void initState() {
    super.initState();
    _escuchar();
  }

  @override
  void didUpdateWidget(Lectura<T> anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.clave != widget.clave) _datos = _ultimas[widget.clave] as T?;
    if (anterior.clave != widget.clave || anterior.futuro != widget.futuro) {
      _escuchar();
    }
  }

  void _escuchar() {
    final futuro = widget.futuro;
    final clave = widget.clave;
    _leyendo = true;
    futuro.then(
      (datos) {
        _ultimas[clave] = datos;
        if (!mounted || futuro != widget.futuro || clave != widget.clave) {
          return;
        }
        setState(() {
          _datos = datos;
          _error = null;
          _leyendo = false;
        });
      },
      onError: (Object error) {
        if (!mounted || futuro != widget.futuro || clave != widget.clave) {
          return;
        }
        setState(() {
          _error = error;
          _leyendo = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error? when !_leyendo) return widget.error(error);
    final datos = _datos;
    if (datos == null) return widget.cargando;
    return Stack(
      children: [
        widget.datos(datos),
        if (_leyendo)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 2,
              semanticsLabel: 'Actualizando',
            ),
          ),
      ],
    );
  }
}
