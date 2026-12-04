import 'package:flutter/material.dart';

/// Textos legales publicados como páginas estáticas en `web/legal/`.
const correoPrivacidad = 'privacidad@squadra.lmpablos.com';
final _webLegal = Uri.parse('https://squadra.lmpablos.com/legal/');

Uri textoLegal(String pagina) => _webLegal.resolve('$pagina.html');

/// Enlaces a los textos legales, como botones de texto.
class EnlacesLegales extends StatelessWidget {
  const EnlacesLegales({
    super.key,
    required this.abrir,
    this.completos = false,
  });

  final Future<bool> Function(Uri) abrir;

  /// También cookies, aviso legal y cómo eliminar la cuenta.
  final bool completos;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      for (final (pagina, texto) in [
        ('terminos', 'Términos de uso'),
        ('privacidad', 'Política de privacidad'),
        if (completos) ...[
          ('cookies', 'Cookies'),
          ('aviso-legal', 'Aviso legal'),
        ],
      ])
        TextButton(
          onPressed: () => abrir(textoLegal(pagina)),
          child: Text(texto),
        ),
    ],
  );
}
