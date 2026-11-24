import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/documentos/documento.dart';
import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:url_launcher/url_launcher.dart';

Future<ArchivoElegido?> _elegirConSelector() async {
  final elegido = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: extensionesDocumento,
  );
  if (elegido == null) return null;
  return (nombre: elegido.name, bytes: await elegido.xFile.readAsBytes());
}

/// Una subida que aún no está confirmada: se ve solo en esta pantalla.
class _Subida {
  _Subida(this.titulo, this.categoria, this.archivo);
  final String id = nuevoIdentificador();
  final String titulo;
  final CategoriaDocumento categoria;
  final ArchivoElegido archivo;
  double progreso = 0;
  String? error;
}

class PanelDocumentos extends StatefulWidget {
  const PanelDocumentos({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alCaducar,
    required this.alActualizarFicha,
    this.servicio,
    this.servicioEquipo,
    this.elegirArchivo = _elegirConSelector,
    this.abrirEnlace = launchUrl,
  });

  final String cuenta;
  final Temporada temporada;
  final ServicioDocumentos? servicio;
  final ServicioEquipo? servicioEquipo;
  final VoidCallback alCaducar, alActualizarFicha;
  final Future<ArchivoElegido?> Function() elegirArchivo;
  final Future<bool> Function(Uri) abrirEnlace;

  @override
  State<PanelDocumentos> createState() => _PanelDocumentosState();
}

class _PanelDocumentosState extends State<PanelDocumentos> {
  late final _servicio = widget.servicio ?? DocumentosSupabase();
  late final _equipo = widget.servicioEquipo ?? EquipoSupabase();
  Future<(List<Documento>, List<MiembroEquipo>)>? _consulta;
  final _subidas = <_Subida>[];
  bool _ocupado = false;
  String? _aviso;

  Future<(List<Documento>, List<MiembroEquipo>)> _leer() async {
    final miembros = _equipo.miembros(widget.cuenta, widget.temporada.id)
      ..ignore();
    try {
      final documentos = await _servicio.listar(
        widget.cuenta,
        widget.temporada.id,
      );
      return (documentos, await miembros);
    } catch (causa) {
      throw _interpretar(causa);
    }
  }

  ErrorCuenta _interpretar(Object causa) {
    final error = interpretarErrorDocumento(causa);
    if (mounted) {
      if (error is SesionCaducada) widget.alCaducar();
      if (error is TemporadaSoloLectura) widget.alActualizarFicha();
    }
    return error;
  }

  void _recargar() => setState(() => _consulta = null);

  Future<void> _nuevo() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      final archivo = await widget.elegirArchivo();
      if (!mounted || archivo == null) return;
      try {
        tipoDocumento(archivo);
      } on ErrorCuenta catch (error) {
        setState(() => _aviso = error.mensaje);
        return;
      }
      final datos = await _pedirDatos(
        titulo: tituloDeArchivo(archivo.nombre),
        categoria: CategoriaDocumento.otro,
        accion: 'Subir',
      );
      if (!mounted || datos == null) return;
      final subida = _Subida(datos.$1, datos.$2, archivo);
      setState(() => _subidas.add(subida));
      _subir(subida);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _subir(_Subida subida) async {
    setState(() {
      subida
        ..error = null
        ..progreso = 0;
    });
    try {
      await _servicio.subir(
        widget.cuenta,
        widget.temporada.id,
        id: subida.id,
        titulo: subida.titulo,
        categoria: subida.categoria,
        archivo: subida.archivo,
        alAvanzar: (avance) {
          if (mounted) setState(() => subida.progreso = avance);
        },
      );
      if (!mounted) return;
      setState(() {
        _subidas.remove(subida);
        _aviso = 'Documento «${subida.titulo}» guardado.';
        _consulta = null;
      });
    } catch (causa) {
      if (!mounted) return;
      final error = _interpretar(causa);
      setState(() => subida.error = error.mensaje);
    }
  }

  Future<void> _descartar(_Subida subida) async {
    try {
      await _servicio.eliminar(widget.cuenta, widget.temporada.id, subida.id);
    } catch (causa) {
      // Si la ficha no llegó a crearse, no hay nada que retirar.
      final error = _interpretar(causa);
      if (error.mensaje != 'No se encuentra el documento.') {
        if (mounted) setState(() => subida.error = error.mensaje);
        return;
      }
    }
    if (mounted) setState(() => _subidas.remove(subida));
  }

  Future<(String, CategoriaDocumento)?> _pedirDatos({
    required String titulo,
    required CategoriaDocumento categoria,
    required String accion,
  }) => showDialog<(String, CategoriaDocumento)>(
    context: context,
    useRootNavigator: false,
    builder: (_) => _FormularioDocumento(
      titulo: titulo,
      categoria: categoria,
      accion: accion,
    ),
  );

  Future<void> _abrir(Documento documento) async {
    setState(() => _aviso = null);
    try {
      final enlace = await _servicio.enlace(widget.cuenta, documento);
      if (!await widget.abrirEnlace(enlace) && mounted) {
        setState(() => _aviso = 'No se pudo abrir el documento.');
      }
    } catch (causa) {
      if (mounted) setState(() => _aviso = _interpretar(causa).mensaje);
    }
  }

  Future<void> _editar(Documento documento) async {
    final datos = await _pedirDatos(
      titulo: documento.titulo,
      categoria: documento.categoria,
      accion: 'Guardar',
    );
    if (!mounted || datos == null) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.editar(
        widget.cuenta,
        widget.temporada.id,
        documento.id,
        datos.$1,
        datos.$2,
      );
      if (!mounted) return;
      setState(() {
        _aviso = 'Cambios guardados.';
        _consulta = null;
      });
    } catch (causa) {
      if (mounted) setState(() => _aviso = _interpretar(causa).mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _eliminar(Documento documento) async {
    final confirmado = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar documento?'),
        content: Text(
          'Se borrará «${documento.titulo}» y su archivo para todo el equipo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmado != true) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.eliminar(
        widget.cuenta,
        widget.temporada.id,
        documento.id,
      );
      if (!mounted) return;
      setState(() {
        _aviso = 'Documento eliminado.';
        _consulta = null;
      });
    } catch (causa) {
      if (!mounted) return;
      final error = _interpretar(causa);
      // Retirada a medias: ya no se lista; se vuelve a leer y se avisa.
      setState(() {
        _aviso = error.mensaje;
        _consulta = null;
      });
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _detalle(Documento documento, String autor) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: false,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (contexto) {
          void tras(void Function(Documento) accion) {
            Navigator.pop(contexto);
            accion(documento);
          }

          final textos = Theme.of(contexto).textTheme;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Semantics(
                    header: true,
                    child: Text(documento.titulo, style: textos.headlineSmall),
                  ),
                  Text(
                    '${documento.categoria.etiqueta} · '
                    '${etiquetaTipo(documento.tipoMime)} · '
                    '${tamanoLegible(documento.tamano)}',
                    style: textos.bodySmall?.copyWith(fontSize: 14),
                  ),
                  Text(
                    'Subido por $autor el ${fechaCorta(documento.subidoEl)}',
                    style: textos.bodySmall?.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => tras(_abrir),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Abrir'),
                  ),
                  if (widget.temporada.puedeModificar(
                    widget.cuenta,
                    documento.autorId,
                  ))
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => tras(_editar),
                            child: const Text('Editar'),
                          ),
                        ),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => tras(_eliminar),
                            child: const Text('Eliminar'),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(List<Documento>, List<MiembroEquipo>)>(
        future: _consulta ??= _leer(),
        builder: (context, respuesta) {
          if (respuesta.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Cargando documentos',
            );
          }
          if (respuesta.hasError) {
            final error = respuesta.error;
            return ErrorLecturaTemporada(
              error is ErrorCuenta
                  ? error.mensaje
                  : interpretarErrorDocumento(error!).mensaje,
              reintentar: _recargar,
            );
          }
          final (documentos, miembros) = respuesta.requireData;
          return _lista(documentos, miembros);
        },
      );

  Widget _lista(List<Documento> documentos, List<MiembroEquipo> miembros) {
    final nombres = {for (final m in miembros) m.usuarioId: m.nombre};
    String nombre(String id) => nombres[id] ?? 'Antiguo miembro';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En móvil el botón baja debajo del título en vez de estrujarlo.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          runSpacing: 12,
          children: [
            const TituloHoja(
              'Documentos del equipo',
              nota: 'PDF, JPEG o PNG de hasta 10 MB',
            ),
            if (widget.temporada.puedeEscribir)
              FilledButton.icon(
                onPressed: _ocupado ? null : _nuevo,
                icon: const Icon(Icons.upload_file),
                label: const Text('Subir documento'),
              ),
          ],
        ),
        if (_aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(liveRegion: true, child: Text(_aviso!)),
          ),
        const SizedBox(height: 20),
        if (documentos.isEmpty && _subidas.isEmpty)
          Text(
            widget.temporada.puedeEscribir
                ? 'Aún no hay documentos. Guarda el primero con «Subir documento».'
                : 'Aún no hay documentos disponibles.',
          )
        else
          LayoutBuilder(
            builder: (context, limites) {
              const hueco = 16.0;
              final columnas = (limites.maxWidth / 190).floor().clamp(2, 5);
              final ancho =
                  (limites.maxWidth - hueco * (columnas - 1)) / columnas;
              return Wrap(
                spacing: hueco,
                runSpacing: hueco + 6,
                children: [
                  for (final subida in _subidas)
                    SizedBox(
                      width: ancho,
                      child: _FundaSubida(
                        subida: subida,
                        reintentar: () => _subir(subida),
                        descartar: () => _descartar(subida),
                      ),
                    ),
                  for (final documento in documentos)
                    SizedBox(
                      width: ancho,
                      child: _Funda(
                        documento: documento,
                        autor: nombre(documento.autorId),
                        alTocar: () =>
                            _detalle(documento, nombre(documento.autorId)),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Funda de plástico con su pinza: el marco común de cada documento.
class _MarcoFunda extends StatelessWidget {
  const _MarcoFunda({required this.hoja, required this.pie, this.alTocar});
  final Widget hoja;
  final List<Widget> pie;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0x24FFFFFF)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x1AFFFFFF), Color(0x08FFFFFF)],
            ),
          ),
          child: InkWell(
            onTap: alTocar,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 26, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [hoja, const SizedBox(height: 4), ...pie],
              ),
            ),
          ),
        ),
      ),
      const Positioned(
        top: -10,
        left: 18,
        child: ExcludeSemantics(
          child: CustomPaint(size: Size(26, 44), painter: _Pinza()),
        ),
      ),
    ],
  );
}

class _Pinza extends CustomPainter {
  const _Pinza();

  @override
  void paint(Canvas canvas, Size size) {
    final radio = size.width / 2;
    final trazo = Paint()
      ..color = const Color(0xFFB9BEC7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    // Un óvalo abierto por abajo, como un clip que muerde la funda.
    final camino = Path()
      ..moveTo(0, size.height - 6)
      ..lineTo(0, radio)
      ..arcToPoint(Offset(size.width, radio), radius: Radius.circular(radio))
      ..lineTo(size.width, size.height - 14);
    canvas.drawPath(camino, trazo);
  }

  @override
  bool shouldRepaint(_Pinza anterior) => false;
}

/// La hoja que asoma dentro de la funda, con el tipo de archivo.
class _Hoja extends StatelessWidget {
  const _Hoja(this.texto, {this.oscura = false, this.color});
  final String texto;
  final bool oscura;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    height: 76,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: oscura ? TemaSquadra.borde : TemaSquadra.tinta,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      texto,
      style: TextStyle(
        fontFamily: TemaSquadra.titular,
        fontSize: 22,
        color: color ?? (oscura ? TemaSquadra.tinta : TemaSquadra.fondo),
        fontFeatures: TemaSquadra.cifras,
      ),
    ),
  );
}

class _Funda extends StatelessWidget {
  const _Funda({
    required this.documento,
    required this.autor,
    required this.alTocar,
  });
  final Documento documento;
  final String autor;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '${documento.titulo}, ${etiquetaTipo(documento.tipoMime)}, '
        'subido por $autor',
    excludeSemantics: true,
    child: _MarcoFunda(
      alTocar: alTocar,
      hoja: _Hoja(etiquetaTipo(documento.tipoMime)),
      pie: [
        Text(
          documento.titulo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        Text(
          '$autor · ${fechaCorta(documento.subidoEl)} · '
          '${tamanoLegible(documento.tamano)}',
          style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
        ),
      ],
    ),
  );
}

class _FundaSubida extends StatelessWidget {
  const _FundaSubida({
    required this.subida,
    required this.reintentar,
    required this.descartar,
  });
  final _Subida subida;
  final VoidCallback reintentar, descartar;

  @override
  Widget build(BuildContext context) {
    final porcentaje = (subida.progreso * 100).floor();
    final error = subida.error;
    return _MarcoFunda(
      hoja: _Hoja(
        error == null ? '$porcentaje %' : 'Sin subir',
        oscura: true,
        color: error == null ? null : TemaSquadra.error,
      ),
      pie: [
        Text(
          subida.titulo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        if (error == null) ...[
          LinearProgressIndicator(
            value: subida.progreso,
            color: TemaSquadra.colorDocumentos,
            semanticsLabel: 'Subiendo ${subida.titulo}',
            semanticsValue: '$porcentaje %',
          ),
          Text(
            'Subiendo · ${tamanoLegible(subida.archivo.bytes.length)}',
            style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
          ),
        ] else ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: const TextStyle(fontSize: 12, color: TemaSquadra.error),
            ),
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: reintentar,
                child: const Text('Reintentar'),
              ),
              TextButton(onPressed: descartar, child: const Text('Descartar')),
            ],
          ),
        ],
      ],
    );
  }
}

class _FormularioDocumento extends StatefulWidget {
  const _FormularioDocumento({
    required this.titulo,
    required this.categoria,
    required this.accion,
  });
  final String titulo, accion;
  final CategoriaDocumento categoria;

  @override
  State<_FormularioDocumento> createState() => _FormularioDocumentoState();
}

class _FormularioDocumentoState extends State<_FormularioDocumento> {
  late final _titulo = TextEditingController(text: widget.titulo);
  late var _categoria = widget.categoria;
  final _clave = GlobalKey<FormState>();

  @override
  void dispose() {
    _titulo.dispose();
    super.dispose();
  }

  void _enviar() {
    if (!_clave.currentState!.validate()) return;
    Navigator.pop(context, (_titulo.text.trim(), _categoria));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Datos del documento'),
    content: Form(
      key: _clave,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            TextFormField(
              controller: _titulo,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Título'),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _enviar(),
              validator: (valor) => valor == null || valor.trim().isEmpty
                  ? 'Escribe un título.'
                  : null,
            ),
            DropdownButtonFormField<CategoriaDocumento>(
              initialValue: _categoria,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                for (final c in CategoriaDocumento.values)
                  DropdownMenuItem(value: c, child: Text(c.etiqueta)),
              ],
              onChanged: (c) => setState(() => _categoria = c ?? _categoria),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _enviar, child: Text(widget.accion)),
    ],
  );
}
