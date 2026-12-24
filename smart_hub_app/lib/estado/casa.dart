import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controles/ar.dart';
import '../controles/ar_google.dart';
import '../controles/ar_tuya.dart';
import '../controles/controle_tv.dart';
import '../controles/lg.dart';
import '../controles/roku.dart';
import '../controles/samsung.dart';
import '../modelos/aparelho.dart';
import '../modelos/cena.dart';
import '../servicos/descoberta.dart';

/// Os aparelhos guardados e o controle vivo de cada um.
class Casa extends ChangeNotifier {
  Casa(this._prefs, [this._cofre = const FlutterSecureStorage()]);

  static const _lista = 'aparelhos_v2';
  final SharedPreferences _prefs;
  final FlutterSecureStorage _cofre;

  List<Aparelho> aparelhos = [];
  List<Cena> cenas = [];
  final _controles = <String, ChangeNotifier>{};
  Descoberta? _vigia;
  bool pronta = false;

  /// Achados na rede que ainda não foram adicionados.
  List<Aparelho> novos = [];
  final _ignorados = <String>{};

  void ignorar(Aparelho a) {
    _ignorados.add(a.id);
    novos = novos.where((x) => x.id != a.id).toList();
    notifyListeners();
  }

  /// Só os que já têm controle montado: durante a abertura e o cadastro a lista chega antes.
  List<Aparelho> get aVista => [
    for (final a in aparelhos)
      if (_controles.containsKey(a.id)) a,
  ];

  Future<void> abrir() async {
    final guardado = _prefs.getString(_lista);
    if (guardado == null) {
      await _trazerDoAntigo();
    } else {
      aparelhos = [for (final a in (jsonDecode(guardado) as List).cast<Map<dynamic, dynamic>>()) Aparelho.deJson(a.cast<String, dynamic>())];
    }
    cenas = [for (final c in jsonDecode(_prefs.getString('cenas') ?? '[]') as List) Cena.deJson((c as Map).cast<String, dynamic>())];
    for (final a in aparelhos) {
      await _montar(a);
    }
    pronta = true;
    notifyListeners();
    unawaited(acharDeNovo());
  }

  /// Aproveita os aparelhos e as permissões salvas pela versão 1.0.
  Future<void> _trazerDoAntigo() async {
    for (final texto in _prefs.getStringList('saved_devices_json') ?? const <String>[]) {
      try {
        final j = (jsonDecode(texto) as Map).cast<String, dynamic>();
        final ip = j['ip'] as String;
        final marca = switch (j['brand']) {
          'lg' => Marca.lg,
          'samsung' => Marca.samsung,
          'aoc' || 'tcl' => Marca.roku,
          'philco' => Marca.tuya,
          _ => null,
        };
        if (marca == null) continue;
        final id = marca == Marca.tuya ? '${j['deviceId'] ?? 'tuya:$ip'}' : '${marca.name}:$ip';
        final chave = switch (marca) {
          Marca.lg => await _cofre.read(key: 'lg_key_$ip') ?? _prefs.getString('lg_key_$ip'),
          Marca.samsung => await _cofre.read(key: 'samsung_token_$ip'),
          Marca.tuya => ((jsonDecode(await _cofre.read(key: 'tuya_ac_$ip') ?? '{}')) as Map)['localKey'] as String?,
          Marca.roku => null,
        };
        aparelhos.add(Aparelho(id: id, nome: '${j['name']}', marca: marca, ip: ip, mac: j['macAddress'] as String?));
        if (chave != null) await _cofre.write(key: 'chave_$id', value: chave);
      } catch (e) {
        debugPrint('Aparelho antigo ignorado: ${e.runtimeType}');
      }
    }
    await _salvar();
    // A 1.0 deixava a chave da LG fora do cofre.
    for (final k in _prefs.getKeys().where((k) => k.startsWith('lg_key_')).toList()) {
      await _prefs.remove(k);
    }
  }

  Future<void> _salvar() => _prefs.setString(_lista, jsonEncode([for (final a in aparelhos) a.paraJson()]));

  ControleTv tv(Aparelho a) => _controles[a.id]! as ControleTv;
  ControleAr ar(Aparelho a) => _controles[a.id]! as ControleAr;
  Listenable controle(Aparelho a) => _controles[a.id]!;

  Future<void> _montar(Aparelho a) async {
    final chave = await _cofre.read(key: 'chave_${a.id}');
    Future<void> guardar(String nova) => _cofre.write(key: 'chave_${a.id}', value: nova);
    _controles.remove(a.id)?.dispose();
    switch (a.marca) {
      case Marca.lg:
        final c = ControleLg(
          ip: a.ip,
          mac: a.mac,
          chave: chave,
          aoReceberChave: guardar,
          aoDescobrirMac: (m) => _trocar(a.id, (x) => x.copia(mac: m)),
        );
        _controles[a.id] = c;
        // Sem permissão ainda, só conecta quando a pessoa abrir: senão a TV pede aceite do nada.
        if (chave != null) {
          unawaited(c.conectar());
        } else {
          c.energia = Energia.desligada;
          unawaited(c.espiar());
        }
      case Marca.samsung:
        final c = ControleSamsung(ip: a.ip, mac: a.mac, chave: chave, aoReceberChave: guardar);
        _controles[a.id] = c;
        if (chave != null) {
          unawaited(c.conectar());
        } else {
          c.energia = Energia.desligada;
          unawaited(c.espiar());
        }
      case Marca.roku:
        unawaited((_controles[a.id] = ControleRoku(ip: a.ip, mac: a.mac)).conectar());
      case Marca.tuya:
        final google = a.googleId;
        final ControleAr c = chave == null && google != null ? ArGoogle(google) : ArTuya(ip: a.ip, id: a.id, chave: chave, versao: a.versaoTuya);
        c.esquenta = a.esquenta;
        _controles[a.id] = c;
        unawaited(c.temChave ? c.conectar() : c.espiar());
    }
  }

  Future<void> _trocar(String id, Aparelho Function(Aparelho) muda) async {
    aparelhos = [for (final a in aparelhos) a.id == id ? muda(a) : a];
    await _salvar();
    notifyListeners();
  }

  Future<Aparelho> adicionar(Aparelho novo, {String? nome}) async {
    final a = novo.copia(nome: nome);
    aparelhos = [...aparelhos.where((x) => x.id != a.id), a];
    novos = novos.where((x) => x.id != a.id).toList();
    await _salvar();
    await _montar(a);
    notifyListeners();
    return a;
  }

  Future<void> renomear(Aparelho a, String nome) => _trocar(a.id, (x) => x.copia(nome: nome));

  Future<void> remover(Aparelho a) async {
    aparelhos = aparelhos.where((x) => x.id != a.id).toList();
    await _salvar();
    if (cenas.any((c) => c.passos.any((p) => p.aparelho == a.id))) {
      await _salvarCenas([for (final c in cenas) Cena(id: c.id, nome: c.nome, passos: c.passos.where((p) => p.aparelho != a.id).toList())]);
    }
    await _cofre.delete(key: 'chave_${a.id}');
    notifyListeners();
    _controles.remove(a.id)?.dispose();
  }

  Future<void> guardarChaveDoAr(Aparelho a, String chave) async {
    await _cofre.write(key: 'chave_${a.id}', value: chave);
    await _montar(a);
    notifyListeners();
  }

  Future<void> ligarPeloGoogle(Aparelho a, String googleId) async {
    await _trocar(a.id, (x) => x.copia(googleId: googleId));
    await _montar(aparelhos.firstWhere((x) => x.id == a.id));
    notifyListeners();
  }

  Future<void> definirEsquenta(Aparelho a, bool sim) async {
    ar(a).esquenta = sim;
    await _trocar(a.id, (x) => x.copia(esquenta: sim));
  }

  /// O roteador pode ter trocado o IP: reconhece cada aparelho pela identidade fixa.
  Future<void> acharDeNovo() async {
    _vigia?.fechar();
    final d = _vigia = Descoberta();
    d.achados.listen((achado) async {
      final antigo = aparelhos
          .where((a) => a.id == achado.id || (a.ip == achado.ip && a.marca == achado.marca && a.id.contains(':${a.ip}')))
          .firstOrNull;
      if (antigo == null) {
        if (!_ignorados.contains(achado.id)) {
          novos = [...novos.where((x) => x.id != achado.id), achado];
          notifyListeners();
        }
        return;
      }
      if (antigo.id == achado.id && antigo.ip == achado.ip) return;
      final chave = await _cofre.read(key: 'chave_${antigo.id}');
      if (chave != null && antigo.id != achado.id) {
        await _cofre.write(key: 'chave_${achado.id}', value: chave);
        await _cofre.delete(key: 'chave_${antigo.id}');
      }
      if (antigo.id != achado.id) {
        await _salvarCenas([
          for (final c in cenas)
            Cena(
              id: c.id,
              nome: c.nome,
              passos: [
                for (final p in c.passos)
                  p.aparelho == antigo.id ? Passo(achado.id, ligar: p.ligar, volume: p.volume, app: p.app, alvo: p.alvo, modo: p.modo) : p,
              ],
            ),
        ]);
      }
      final certo = achado.copia(nome: antigo.nome, mac: antigo.mac, casa: antigo.casa, googleId: antigo.googleId, esquenta: antigo.esquenta);
      final velho = antigo.id == certo.id ? null : _controles.remove(antigo.id);
      aparelhos = [for (final a in aparelhos) a.id == antigo.id ? certo : a];
      await _salvar();
      await _montar(certo);
      notifyListeners();
      velho?.dispose();
    });
    await d.procurar();
    await Future<void>.delayed(const Duration(seconds: 12));
    if (_vigia == d) {
      d.fechar();
      _vigia = null;
    }
  }

  Future<void> guardarCena(Cena c) => _salvarCenas([
    for (final x in cenas)
      if (x.id == c.id) c else x,
    if (!cenas.any((x) => x.id == c.id)) c,
  ]);

  Future<void> removerCena(Cena c) => _salvarCenas(cenas.where((x) => x.id != c.id).toList());

  Future<void> _salvarCenas(List<Cena> novas) async {
    cenas = novas;
    notifyListeners();
    await _prefs.setString('cenas', jsonEncode([for (final c in cenas) c.paraJson()]));
  }

  /// Faz tudo ao mesmo tempo e devolve o nome de quem não obedeceu.
  Future<List<String>> rodar(Cena cena) async {
    final falhas = <String>[];
    await Future.wait([
      for (final p in cena.passos)
        if (aparelhos.where((a) => a.id == p.aparelho).firstOrNull case final a?)
          () async {
            try {
              await (a.ehAr ? _passoAr(ar(a), p) : _passoTv(tv(a), p));
            } catch (_) {
              falhas.add(a.nome);
            }
          }(),
    ]);
    return falhas;
  }

  Future<void> _passoTv(ControleTv c, Passo p) async {
    if (!p.ligar) {
      if (c.energia == Energia.ligada) await c.desligar();
      return;
    }
    if (c.energia != Energia.ligada) {
      await c.ligar();
      await _ate(c, () => c.energia == Energia.ligada, const Duration(seconds: 50));
    }
    if (p.volume case final v?) await c.definirVolume(v);
    if (p.app case final app?) await c.abrirApp(app);
  }

  Future<void> _passoAr(ControleAr c, Passo p) async {
    if (!c.conectado) await c.conectar();
    if (!c.conectado) throw const FalhaControle('O ar não respondeu.');
    if (c.ligado != p.ligar) c.alternar();
    if (!p.ligar) return;
    if (p.alvo case final t?) c.definirAlvo(t);
    if (ModoAr.values.where((m) => m.codigo == p.modo).firstOrNull case final m?) c.definirModo(m);
  }

  static Future<void> _ate(Listenable c, bool Function() pronto, Duration limite) async {
    if (pronto()) return;
    final fim = Completer<void>();
    void olha() {
      if (pronto() && !fim.isCompleted) fim.complete();
    }

    c.addListener(olha);
    try {
      await fim.future.timeout(limite);
    } finally {
      c.removeListener(olha);
    }
  }

  void acordou() {
    for (final c in _controles.values) {
      if (c is ControleTv && c.energia == Energia.desligada) {
        final semChave = (c is ControleLg && c.chave == null) || (c is ControleSamsung && c.chave == null);
        unawaited(semChave ? c.espiar() : c.conectar());
      } else if (c is ControleAr && !c.temChave) {
        unawaited(c.espiar());
      }
    }
    if (pronta && _vigia == null) unawaited(acharDeNovo());
  }

  @override
  void dispose() {
    _vigia?.fechar();
    for (final c in _controles.values) {
      c.dispose();
    }
    super.dispose();
  }
}
