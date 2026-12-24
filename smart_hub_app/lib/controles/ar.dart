import 'dart:async';

import 'package:flutter/foundation.dart';

enum ModoAr {
  frio('cold', 'Frio'),
  quente('hot', 'Quente'),
  auto('auto', 'Auto'),
  seco('wet', 'Seco'),
  vento('wind', 'Ventilar');

  const ModoAr(this.codigo, this.nome);
  final String codigo;
  final String nome;

  static ModoAr? de(Object? codigo) => values.where((m) => m.codigo == codigo).firstOrNull;
}

class TimerDoAr {
  const TimerDoAr(this.fim, {required this.liga});
  final DateTime fim;
  final bool liga;

  static TimerDoAr? de(Map<String, Object?>? m) =>
      m == null ? null : TimerDoAr(DateTime.fromMillisecondsSinceEpoch(m['fim']! as int), liga: m['liga']! as bool);
}

enum AjusteAr { ligado, alvo, modo, vento, balanco }

/// O que a tela sabe do ar. Quem fala com ele é [ArTuya] (rede de casa) ou [ArGoogle] (conta do Google Home).
abstract class ControleAr extends ChangeNotifier {
  static const minimo = 16;
  static const maximo = 30;

  bool conectado = false;
  bool ligado = false;
  int alvo = 23;
  int? ambiente;
  ModoAr modo = ModoAr.frio;
  String vento = 'auto';
  bool balanco = false;
  String? erro;

  Timer? _atraso;
  final _pendente = <AjusteAr, Object>{};
  bool _fechado = false;

  @protected
  bool get fechado => _fechado;

  @protected
  bool get temPendente => _pendente.isNotEmpty;

  /// Já dá pra mandar nele: tem a chave ou a autorização.
  bool get temChave;
  bool get temVento => true;

  /// O Google diz que todo ar esquenta. Quem sabe se tem "Quente" é a pessoa.
  bool esquenta = false;
  List<ModoAr> get modos => [
    for (final m in ModoAr.values)
      if (m != ModoAr.quente || esquenta || modo == ModoAr.quente) m,
  ];
  bool get temBalanco => false;

  bool get temTimer => false;
  TimerDoAr? timer;
  bool armandoTimer = false;

  /// Desliga daqui a [minutos] se o ar está ligado; liga, se está desligado. Nulo cancela.
  Future<void> armarTimer(int? minutos) async {}

  /// Respondeu na rede, mesmo que ainda falte conectar.
  bool naRede = false;

  Future<void> espiar();
  Future<void> conectar();

  @protected
  Future<void> enviar(Map<AjusteAr, Object> lote);

  @protected
  Future<void> atualizar();

  @protected
  void avisar() {
    if (!_fechado) notifyListeners();
  }

  /// Junta os toques rápidos num comando só, pra não entupir o ar.
  void _mandar(AjusteAr ajuste, Object valor) {
    _pendente[ajuste] = valor;
    avisar();
    _atraso?.cancel();
    _atraso = Timer(const Duration(milliseconds: 280), () async {
      final lote = Map.of(_pendente);
      try {
        await enviar(lote);
        erro = null;
      } catch (e) {
        erro = '$e';
      }
      for (final e in lote.entries) {
        if (_pendente[e.key] == e.value) _pendente.remove(e.key);
      }
      if (!_fechado) await atualizar();
    });
  }

  void alternar() {
    ligado = !ligado;
    _mandar(AjusteAr.ligado, ligado);
  }

  void definirAlvo(int t) {
    final novo = t.clamp(minimo, maximo);
    if (novo == alvo) return;
    alvo = novo;
    _mandar(AjusteAr.alvo, alvo);
  }

  void definirModo(ModoAr m) {
    modo = m;
    _mandar(AjusteAr.modo, m.codigo);
  }

  void definirVento(String v) {
    vento = v;
    _mandar(AjusteAr.vento, v);
  }

  void alternarBalanco() {
    if (!temBalanco) return;
    balanco = !balanco;
    _mandar(AjusteAr.balanco, balanco);
  }

  @override
  void dispose() {
    _fechado = true;
    _atraso?.cancel();
    super.dispose();
  }
}
