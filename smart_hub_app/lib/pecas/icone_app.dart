import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../controles/controle_tv.dart';
import '../tema.dart';

/// Ícone que a própria TV entrega, com a letra do app de reserva.
class IconeApp extends StatelessWidget {
  const IconeApp(this.app, {super.key, this.tamanho = 56});
  final AppTv app;
  final double tamanho;

  static final _guardados = <Uri, Future<Uint8List?>>{};

  static Future<Uint8List?> baixar(Uri url) async {
    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..badCertificateCallback = (_, host, _) => host == url.host;
    try {
      final r = await (await cliente.getUrl(url)).close().timeout(const Duration(seconds: 6));
      if (r.statusCode != 200) return null;
      final b = await consolidateHttpClientResponseBytes(r);
      return b.length > 2 * 1024 * 1024 ? null : b;
    } catch (_) {
      _guardados.remove(url);
      return null;
    } finally {
      cliente.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final raio = BorderRadius.circular(tamanho * .24);
    final cor = app.cor == null ? Cores.pecaAlta : Color(app.cor!);
    final url = app.icone;
    final letraInicial = Center(
      child: Text(
        app.nome.isEmpty ? '?' : app.nome.characters.first.toUpperCase(),
        style: letra(tamanho * .46, peso: 700, cor: cor.computeLuminance() > .5 ? Colors.black87 : Cores.texto),
      ),
    );
    return Container(
      width: tamanho,
      height: tamanho,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: cor, borderRadius: raio),
      child: url == null || !url.hasAuthority
          ? letraInicial
          : FutureBuilder(
              future: _guardados[url] ??= baixar(url),
              builder: (context, r) => r.data == null
                  ? letraInicial
                  : Image.memory(
                      r.data!,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      cacheWidth: (tamanho * MediaQuery.devicePixelRatioOf(context)).round(),
                      errorBuilder: (_, _, _) => letraInicial,
                    ),
            ),
    );
  }
}
