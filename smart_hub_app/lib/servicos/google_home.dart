import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../controles/ar.dart';

/// Retrato de um ar-condicionado visto pelo Google Home.
class ArVisto {
  ArVisto(Map<Object?, Object?> m)
    : id = m['id']! as String,
      nome = m['nome'] as String? ?? 'Ar-condicionado',
      naLinha = m['naLinha'] as bool? ?? true,
      ligado = m['ligado'] as bool? ?? false,
      modo = m['modo'] as String?,
      alvo = (m['alvo'] as num?)?.round(),
      ambiente = (m['ambiente'] as num?)?.round(),
      vento = m['vento'] as String?,
      temVento = m['temVento'] as bool? ?? false;

  final String id, nome;
  final bool naLinha, ligado, temVento;
  final String? modo, vento;
  final int? alvo, ambiente;
}

/// Ponte com o Google Home do celular. Só enxerga o que a pessoa autorizou.
class GoogleHome {
  GoogleHome._();
  static final eu = GoogleHome._();

  static const _canal = MethodChannel('com.smarthub.smart_hub_app/google_home');
  static const _eventos = EventChannel('com.smarthub.smart_hub_app/google_home/ares');

  final ares = ValueNotifier<List<ArVisto>>(const []);
  StreamSubscription<Object?>? _escuta;

  void escutar({bool denovo = false}) {
    if (denovo) {
      unawaited(_escuta?.cancel());
      _escuta = null;
    }
    _escuta ??= _eventos.receiveBroadcastStream().listen(
      (e) => ares.value = [for (final m in (e! as List).cast<Map<Object?, Object?>>()) ArVisto(m)],
      onError: (Object e) {
        debugPrint('Google Home: ${e.runtimeType}');
        _escuta = null;
      },
    );
  }

  /// Nulo quando o Google Home não respondeu a tempo.
  Future<bool?> autorizado() async {
    try {
      return await _canal.invokeMethod<bool>('autorizado');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> autorizar() async => await _canal.invokeMethod<String>('autorizar') == 'SUCCESS';

  Future<void> mandar(String id, Map<String, Object> ajustes) => _canal.invokeMethod<void>('mandar', {'id': id, ...ajustes});

  /// Minutos nulos cancelam o timer que estiver rodando.
  Future<TimerDoAr?> armarTimer(String id, int? minutos, {required bool liga}) async =>
      TimerDoAr.de(await _canal.invokeMapMethod<String, Object?>('armarTimer', {'id': id, 'minutos': minutos, 'liga': liga}));

  Future<TimerDoAr?> lerTimer(String id) async => TimerDoAr.de(await _canal.invokeMapMethod<String, Object?>('lerTimer', {'id': id}));

  /// Espera a primeira lista com algum ar: depois de autorizar, o Google leva um tempo pra mandar.
  Future<List<ArVisto>> esperarAres({Duration limite = const Duration(seconds: 90)}) async {
    if (ares.value.isNotEmpty) return ares.value;
    final chegou = Completer<void>();
    void olha() {
      if (ares.value.isNotEmpty && !chegou.isCompleted) chegou.complete();
    }

    ares.addListener(olha);
    try {
      await chegou.future.timeout(limite, onTimeout: () {});
    } finally {
      ares.removeListener(olha);
    }
    return ares.value;
  }
}
