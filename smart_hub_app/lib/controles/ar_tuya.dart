import 'dart:async';

import '../core/tuya_local_client.dart';
import 'ar.dart';
import 'controle_tv.dart' show portaAberta;

/// Ar-condicionado Tuya (Philco) direto pela rede de casa, com a chave dele.
class ArTuya extends ControleAr {
  ArTuya({required this.ip, required this.id, this.chave, String? versao}) : versao = double.tryParse(versao ?? '') ?? 3.3;

  final String ip;
  final String id;
  final String? chave;
  final double versao;

  String? _dpBalanco;
  TuyaLocalClient? _cliente;
  Timer? _ronda;

  @override
  bool get temChave => chave != null;

  @override
  bool get temBalanco => _dpBalanco != null;

  @override
  Future<void> espiar() async {
    naRede = await portaAberta(ip, 6668);
    avisar();
  }

  @override
  Future<void> conectar() async {
    final k = chave;
    if (k == null || fechado) return;
    _cliente ??= TuyaLocalClient(ip: ip, devId: id, localKey: k, protocolVersion: versao);
    _ronda ??= Timer.periodic(const Duration(seconds: 10), (_) => unawaited(atualizar()));
    await atualizar();
  }

  @override
  Future<void> atualizar() async {
    if (temPendente || fechado) return;
    try {
      final d = await _cliente!.status();
      if (temPendente) return;
      ligado = _sim(d['1']);
      alvo = _numero(d['2'])?.clamp(ControleAr.minimo, ControleAr.maximo) ?? alvo;
      ambiente = _numero(d['3']);
      modo = ModoAr.de('${d['4']}') ?? modo;
      vento = '${d['5'] ?? vento}';
      for (final dp in const ['104', '9', '15']) {
        if (d[dp] is bool) {
          _dpBalanco = dp;
          balanco = d[dp] as bool;
          break;
        }
      }
      conectado = true;
      erro = null;
    } catch (e) {
      conectado = false;
      erro = '$e';
    }
    avisar();
  }

  static bool _sim(Object? v) => v == true || v == 1 || v == 'true';
  static int? _numero(Object? v) => v is num ? v.round() : int.tryParse('$v');

  @override
  Future<void> enviar(Map<AjusteAr, Object> lote) async {
    await _cliente?.setDps({
      for (final MapEntry(:key, :value) in lote.entries)
        switch (key) {
          AjusteAr.ligado => '1',
          AjusteAr.alvo => '2',
          AjusteAr.modo => '4',
          AjusteAr.vento => '5',
          AjusteAr.balanco => _dpBalanco!,
        }: value,
    });
  }

  @override
  void dispose() {
    _ronda?.cancel();
    unawaited(_cliente?.disconnect());
    super.dispose();
  }
}
