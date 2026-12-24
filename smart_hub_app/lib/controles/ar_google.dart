import 'dart:async';

import 'package:flutter/services.dart';

import '../servicos/google_home.dart';
import 'ar.dart';

/// Ar-condicionado comandado pela conta do Google Home: não precisa de chave nem do Wi-Fi de casa.
class ArGoogle extends ControleAr {
  ArGoogle(this.googleId);
  final String googleId;

  /// O Google demora a contar que o ar mudou: até lá vale o que a pessoa pediu.
  static const _espera = Duration(seconds: 8);

  bool _autorizado = true;
  bool _escutando = false;
  bool _temVento = false;
  bool _leuTimer = false;
  Timer? _volta, _fimDoTimer;
  final _pedido = <AjusteAr, (Object, DateTime)>{};

  @override
  bool get temChave => _autorizado;

  @override
  bool get temVento => _temVento;

  @override
  bool get temTimer => true;

  @override
  Future<void> armarTimer(int? minutos) async {
    if (armandoTimer) return;
    armandoTimer = true;
    avisar();
    try {
      _mostrarTimer(await GoogleHome.eu.armarTimer(googleId, minutos, liga: !ligado));
      erro = null;
    } on PlatformException {
      erro = 'O Google Home não aceitou o timer.';
    } finally {
      armandoTimer = false;
      avisar();
    }
  }

  Future<void> _lerTimer() async {
    try {
      final t = await GoogleHome.eu.lerTimer(googleId);
      if (!armandoTimer) _mostrarTimer(t);
      avisar();
    } on PlatformException {
      _leuTimer = false;
    }
  }

  void _mostrarTimer(TimerDoAr? t) {
    timer = t;
    _fimDoTimer?.cancel();
    if (t == null || fechado) return;
    _fimDoTimer = Timer(t.fim.difference(DateTime.now()), () {
      timer = null;
      avisar();
    });
  }

  @override
  Future<void> espiar() async {}

  @override
  Future<void> conectar() async {
    if (fechado) return;
    final google = GoogleHome.eu..escutar();
    if (!_escutando) {
      _escutando = true;
      google.ares.addListener(_ler);
    }
    _ler();
    if (conectado) return;
    if (await google.autorizado() == false) {
      _autorizado = false;
      avisar();
      return;
    }
    await google.esperarAres(limite: const Duration(seconds: 45));
    if (!conectado && !fechado) {
      erro = 'O Google Home não mostrou o ar.';
      avisar();
    }
  }

  void _ler() {
    if (fechado || temPendente) return;
    final visto = GoogleHome.eu.ares.value.where((a) => a.id == googleId).firstOrNull;
    if (visto == null) {
      if (conectado) {
        conectado = false;
        avisar();
      }
      return;
    }
    conectado = visto.naLinha;
    erro = visto.naLinha ? null : 'O ar está sem internet.';
    ligado = _vale(AjusteAr.ligado, visto.ligado);
    alvo = _vale(AjusteAr.alvo, visto.alvo?.clamp(ControleAr.minimo, ControleAr.maximo) ?? alvo);
    modo = ModoAr.de(_vale(AjusteAr.modo, visto.modo ?? modo.codigo)) ?? modo;
    vento = _vale(AjusteAr.vento, visto.vento ?? vento);
    ambiente = visto.ambiente;
    _temVento = visto.temVento;
    avisar();
    if (!_leuTimer) {
      _leuTimer = true;
      unawaited(_lerTimer());
    }
  }

  T _vale<T extends Object>(AjusteAr ajuste, T visto) {
    final p = _pedido[ajuste];
    if (p == null) return visto;
    if (p.$1 == visto || DateTime.now().difference(p.$2) > _espera) {
      _pedido.remove(ajuste);
      return visto;
    }
    return p.$1 as T;
  }

  @override
  Future<void> enviar(Map<AjusteAr, Object> lote) async {
    try {
      await GoogleHome.eu.mandar(googleId, {for (final e in lote.entries) e.key.name: e.value});
      final agora = DateTime.now();
      for (final e in lote.entries) {
        _pedido[e.key] = (e.value, agora);
      }
    } catch (_) {
      lote.keys.forEach(_pedido.remove);
      throw 'O ar não aceitou. Tenta de novo.';
    }
  }

  @override
  Future<void> atualizar() async {
    final falha = erro;
    _ler();
    if (falha != null && conectado) {
      erro = falha;
      avisar();
    }
    _volta?.cancel();
    _volta = Timer(_espera + const Duration(seconds: 1), _ler);
  }

  @override
  void dispose() {
    _volta?.cancel();
    _fimDoTimer?.cancel();
    if (_escutando) GoogleHome.eu.ares.removeListener(_ler);
    super.dispose();
  }
}
