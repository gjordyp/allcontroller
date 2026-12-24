// ignore_for_file: avoid_print
// Prova a busca na rede de verdade: flutter test tool/busca_real.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_hub_app/servicos/descoberta.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('acha os aparelhos da casa', () async {
    HttpOverrides.global = null;
    final r = Stopwatch()..start();
    final d = Descoberta();
    d.achados.listen(
      (a) => print(
        '${r.elapsedMilliseconds} ms: ${a.nome} (${a.marca.nome}) ${a.ip} ${a.modelo ?? ''} id fixo: ${!a.id.contains(a.ip)} tuya ${a.versaoTuya}',
      ),
    );
    await d.procurar();
    print('varredura terminou em ${r.elapsedMilliseconds} ms');
    await Future<void>.delayed(const Duration(seconds: 8));
    d.fechar();
  }, timeout: const Timeout(Duration(seconds: 80)));
}
