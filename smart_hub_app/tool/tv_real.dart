// Prova o controle da LG contra uma TV de verdade.
// ignore_for_file: avoid_print
// flutter test tool/tv_real.dart --dart-define=IP=... [--dart-define=GUARDA=arquivo fora do repo]
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_hub_app/controles/controle_tv.dart';
import 'package:smart_hub_app/controles/lg.dart';
import 'package:smart_hub_app/pecas/icone_app.dart';

const ip = String.fromEnvironment('IP');
const guarda = String.fromEnvironment('GUARDA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('controle LG na TV real', () async {
    HttpOverrides.global = null;
    final arquivo = File(guarda);
    final c = ControleLg(
      ip: ip,
      chave: arquivo.existsSync() ? arquivo.readAsStringSync() : null,
      aoReceberChave: (k) => arquivo.writeAsString(k),
      aoDescobrirMac: (_) async => print('MAC aprendido'),
    );
    c.addListener(() {
      if (c.esperandoAceite) print('PEDINDO ACEITE');
    });
    await c.conectar();
    expect(c.energia, Energia.ligada);
    await Future<void>.delayed(const Duration(seconds: 4));
    print('apps ${c.apps.length}, entradas ${c.entradas.map((e) => '${e.nome}:${e.conectada}').toList()}, volume ${c.volume}, app ${c.appAtual}');
    print('com cor ${c.apps.where((a) => a.cor != null).length}, ícones https ${c.apps.where((a) => a.icone?.hasAuthority ?? false).length}');
    final app = c.apps.firstWhere((a) => a.icone?.hasAuthority ?? false);
    print('ícone de ${app.nome}: ${(await IconeApp.baixar(app.icone!))?.length} bytes');
    final antes = c.volume!;
    final r = Stopwatch()..start();
    await c.definirVolume(antes + 1);
    print('volume respondeu em ${r.elapsedMilliseconds} ms');
    await c.definirVolume(antes);
    await c.tecla(Tecla.direita);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await c.tecla(Tecla.esquerda);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    c.dispose();
  }, timeout: const Timeout(Duration(seconds: 90)));
}
