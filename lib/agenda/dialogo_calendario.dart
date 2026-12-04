import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Suscribirse a la agenda desde Google Calendar, el iPhone u Outlook.
class DialogoCalendario extends StatefulWidget {
  const DialogoCalendario({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.servicio,
    required this.abrir,
  });

  final String cuenta, temporada;
  final ServicioAgenda servicio;
  final Future<bool> Function(Uri) abrir;

  @override
  State<DialogoCalendario> createState() => _DialogoCalendarioState();
}

class _DialogoCalendarioState extends State<DialogoCalendario> {
  Uri? _enlace;
  String? _error, _aviso;
  bool _ocupado = true;

  @override
  void initState() {
    super.initState();
    _pedir();
  }

  Future<void> _pedir({bool renovar = false}) async {
    setState(() {
      _ocupado = true;
      _error = _aviso = null;
    });
    try {
      final enlace = await widget.servicio.enlaceCalendario(
        widget.cuenta,
        widget.temporada,
        renovar: renovar,
      );
      if (!mounted) return;
      setState(() {
        _enlace = enlace;
        _ocupado = false;
        if (renovar) _aviso = 'Enlace cambiado. El anterior ya no funciona.';
      });
    } catch (causa) {
      if (!mounted) return;
      setState(() {
        _error = interpretarErrorAgenda(causa).mensaje;
        _ocupado = false;
      });
    }
  }

  Future<void> _renovar() async {
    final confirma = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cambiar el enlace?'),
        content: const Text(
          'Los calendarios suscritos con el enlace actual dejarán de '
          'actualizarse. Úsalo si lo has compartido sin querer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cambiar enlace'),
          ),
        ],
      ),
    );
    if (confirma == true) await _pedir(renovar: true);
  }

  Future<void> _abrir(Uri uri) async {
    var abierto = false;
    try {
      abierto = await widget.abrir(uri);
    } catch (_) {
      // Algunas plataformas lanzan una excepción si no pueden abrirlo.
    }
    if (!abierto && mounted) {
      setState(() => _aviso = 'No se pudo abrir. Copia el enlace y pégalo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final enlace = _enlace;
    return AlertDialog(
      title: const Text('Agenda en tu calendario'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            const Text(
              'Suscríbete y tu calendario mostrará los entrenamientos y '
              'partidos de la temporada, y se actualizará solo cuando cambien. '
              'El enlace es personal: no lo compartas.',
            ),
            if (_ocupado)
              const LinearProgressIndicator(
                semanticsLabel: 'Preparando el enlace',
              )
            else if (_error case final error?) ...[
              Text(error, style: const TextStyle(color: TemaSquadra.error)),
              TextButton(onPressed: _pedir, child: const Text('Reintentar')),
            ] else if (enlace != null) ...[
              SelectableText(
                enlace.toString(),
                style: const TextStyle(fontSize: 12),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.icon(
                    onPressed: () =>
                        _abrir(enlace.replace(scheme: 'webcal', port: null)),
                    icon: const Icon(Icons.event_available_outlined),
                    label: const Text('Abrir en mi calendario'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _abrir(
                      Uri.https('calendar.google.com', '/calendar/r', {
                        'cid': enlace.replace(scheme: 'webcal').toString(),
                      }),
                    ),
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('Google Calendar'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: enlace.toString()),
                      );
                      if (mounted) setState(() => _aviso = 'Enlace copiado.');
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar enlace'),
                  ),
                ],
              ),
            ],
            if (_aviso case final aviso?)
              Semantics(liveRegion: true, child: Text(aviso)),
          ],
        ),
      ),
      actions: [
        if (enlace != null && !_ocupado)
          TextButton(onPressed: _renovar, child: const Text('Cambiar enlace')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
