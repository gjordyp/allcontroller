// Prova o teclado numa LG de verdade. Deixa o YouTube aberto antes.
// flutter test tool/teclado_real.dart --dart-define=IP=... --dart-define=GUARDA=arquivo fora do repo
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_hub_app/controles/lg.dart';

const ip = String.fromEnvironment('IP');
const guarda = String.fromEnvironment('GUARDA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('teclado na TV real', () async {
    HttpOverrides.global = null;
    final arquivo = File(guarda);
    final c = ControleLg(
      ip: ip,
      chave: arquivo.existsSync() ? arquivo.readAsStringSync() : null,
      aoReceberChave: (k) => arquivo.writeAsString(k),
      aoDescobrirMac: (_) async {},
    );
    var antes = '';
    c.addListener(() {
      final agora = 'app ${c.appAtual} busca ${c.buscaEm} pede ${c.pedindoTexto} senha ${c.pedindoSenha}';
      if (c.esperandoAceite) print('PEDINDO ACEITE');
      if (agora != antes) print(antes = agora);
    });
    await c.conectar();
    await Future<void>.delayed(const Duration(seconds: 2));
    if (c.buscaEm != null && !const bool.fromEnvironment('SO_CAMPO')) {
      await c.buscar('coral de natal & sinos');
      print('BUSCOU');
      await Future<void>.delayed(const Duration(seconds: 9));
    }
    await c.abrirApp('com.webos.app.browser');
    print('NAVEGADOR');
    await Future<void>.delayed(const Duration(seconds: 7));
    // Encosta o ponteiro no canto e desce até o campo de endereço.
    for (var i = 0; i < 60; i++) {
      c.mover(-60, -60);
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    for (var i = 0; i < 24; i++) {
      c.mover(25, 2);
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    c.clicar();
    print('CLICOU');
    for (var i = 0; i < 12 && !c.pedindoTexto; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (c.pedindoTexto) {
      await c.digitar('gola');
      await c.apagarLetras(2);
      await c.digitar('l do brasil');
      print('ESCREVEU');
      await Future<void>.delayed(const Duration(seconds: 6));
    }
    c.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
