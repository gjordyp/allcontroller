import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:smart_hub_app/controles/ar.dart';
import 'package:smart_hub_app/controles/ar_google.dart';
import 'package:smart_hub_app/estado/casa.dart';
import 'package:smart_hub_app/modelos/aparelho.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test('aparelho vai e volta do armazenamento igual', () {
    const a = Aparelho(id: 'x', nome: 'Sala', marca: Marca.lg, ip: '192.0.2.17', mac: 'aa:bb:cc:dd:ee:ff', modelo: 'NANO79');
    final b = Aparelho.deJson((jsonDecode(jsonEncode(a.paraJson())) as Map).cast<String, dynamic>());
    expect(b.paraJson(), a.paraJson());
  });

  test('traz os aparelhos e permissões da versão antiga', () async {
    SharedPreferences.setMockInitialValues({
      'saved_devices_json': [
        jsonEncode({'name': 'TV da visita', 'brand': 'aoc', 'ip': '127.0.0.1'}),
        jsonEncode({'name': 'TV da sala', 'brand': 'lg', 'ip': '127.0.0.2', 'macAddress': 'aa:bb:cc:dd:ee:ff'}),
        '{quebrado',
      ],
    });
    FlutterSecureStorage.setMockInitialValues({'lg_key_127.0.0.2': 'chave-antiga'});
    final prefs = await SharedPreferences.getInstance();
    final casa = Casa(prefs);
    // Nenhum aviso pode oferecer à tela um aparelho sem controle.
    casa.addListener(() => casa.aVista.forEach(casa.controle));
    final abrindo = casa.abrir();
    casa.notifyListeners();
    await abrindo;
    expect(casa.aVista.length, casa.aparelhos.length);
    expect(casa.aparelhos.map((a) => (a.nome, a.marca)), [('TV da visita', Marca.roku), ('TV da sala', Marca.lg)]);
    expect(await const FlutterSecureStorage().read(key: 'chave_lg:127.0.0.2'), 'chave-antiga');
    expect(prefs.getString('aparelhos_v2'), isNot(contains('chave-antiga')));
    casa.dispose();
  });

  test('aproveita a chave da LG que a 1.0 deixava fora do cofre', () async {
    SharedPreferences.setMockInitialValues({
      'lg_key_127.0.0.2': 'chave-solta',
      'saved_devices_json': [
        jsonEncode({'name': 'TV da sala', 'brand': 'lg', 'ip': '127.0.0.2'}),
      ],
    });
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final casa = Casa(prefs);
    await casa.abrir();
    expect(await const FlutterSecureStorage().read(key: 'chave_lg:127.0.0.2'), 'chave-solta');
    expect(prefs.getString('lg_key_127.0.0.2'), isNull);
    casa.dispose();
  });

  test('ar pelo Google Home: lê, junta os toques e segura o pedido até o Google confirmar', () async {
    final canais = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pedidos = <Map<Object?, Object?>>[];
    var recusar = false;
    canais.setMockMethodCallHandler(const MethodChannel('com.smarthub.smart_hub_app/google_home'), (c) async {
      if (c.method == 'autorizado') return true;
      if (c.method == 'lerTimer') return null;
      if (recusar) throw PlatformException(code: 'RECUSADO');
      if (c.method == 'armarTimer') {
        final minutos = (c.arguments as Map)['minutos'] as int?;
        return minutos == null
            ? null
            : {'fim': DateTime.now().add(Duration(minutes: minutos)).millisecondsSinceEpoch, 'liga': (c.arguments as Map)['liga']};
      }
      pedidos.add(c.arguments as Map<Object?, Object?>);
      return null;
    });
    late MockStreamHandlerEventSink google;
    canais.setMockStreamHandler(
      const EventChannel('com.smarthub.smart_hub_app/google_home/ares'),
      MockStreamHandler.inline(onListen: (_, saida) => google = saida),
    );
    Map<String, Object?> retrato({bool ligado = false, double alvo = 16}) => {
      'id': 'g1',
      'nome': 'ar',
      'naLinha': true,
      'ligado': ligado,
      'modo': 'cold',
      'alvo': alvo,
      'ambiente': 30.0,
      'vento': 'high',
      'temVento': true,
    };

    final ar = ArGoogle('g1');
    final conectando = ar.conectar();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    google.success([retrato()]);
    await conectando;
    expect((ar.conectado, ar.ligado, ar.alvo, ar.ambiente, ar.vento), (true, false, 16, 30, 'high'));
    expect(ar.modos, isNot(contains(ModoAr.quente)));

    ar.alternar();
    ar.definirAlvo(22);
    ar.definirAlvo(23);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(pedidos.single, {'id': 'g1', 'ligado': true, 'alvo': 23});

    google.success([retrato()]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect((ar.ligado, ar.alvo), (true, 23), reason: 'retrato atrasado não desfaz o pedido');

    google.success([retrato(ligado: true, alvo: 23)]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await ar.armarTimer(60);
    expect((ar.timer!.liga, ar.timer!.fim.difference(DateTime.now()).inMinutes), (false, 59));
    await ar.armarTimer(null);
    expect(ar.timer, null);
    recusar = true;
    await ar.armarTimer(60);
    expect((ar.timer, ar.armandoTimer, ar.erro), (null, false, 'O Google Home não aceitou o timer.'));
    ar.definirAlvo(18);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect((ar.alvo, ar.erro), (23, 'O ar não aceitou. Tenta de novo.'));
    ar.dispose();
  });
}
