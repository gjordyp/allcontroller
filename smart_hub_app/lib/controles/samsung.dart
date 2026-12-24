import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../servicos/acordar.dart';
import 'controle_tv.dart';

/// TV Samsung com Tizen (2016+), pela porta segura 8002.
class ControleSamsung extends ControleTv {
  ControleSamsung({required this.ip, this.mac, this.chave, required this.aoReceberChave});

  final String ip;
  final String? mac;
  String? chave;
  final Future<void> Function(String chave) aoReceberChave;

  WebSocket? _canal;
  Timer? _tentar;
  Future<void>? _conectando;

  @override
  Future<void> conectar() => _conectando ??= _conectar().whenComplete(() => _conectando = null);

  Future<void> _conectar() async {
    if (_canal != null || fechado) return;
    _tentar?.cancel();
    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3)
      ..badCertificateCallback = (_, host, _) => host == ip;
    final url = Uri(
      scheme: 'wss',
      host: ip,
      port: 8002,
      path: '/api/v2/channels/samsung.remote.control',
      queryParameters: {'name': base64Encode(utf8.encode('AllController')), 'token': ?chave},
    );
    final pronto = Completer<bool>();
    try {
      final canal = await WebSocket.connect('$url', customClient: cliente).timeout(const Duration(seconds: 4));
      canal.pingInterval = const Duration(seconds: 5);
      _canal = canal;
      if (chave == null) {
        esperandoAceite = true;
        avisar();
      }
      canal.listen(
        (bruto) {
          final m = jsonDecode(bruto as String) as Map<String, dynamic>;
          final dados = m['data'];
          switch (m['event']) {
            case 'ms.channel.connect':
              final nova = dados is Map ? dados['token'] : null;
              if (nova != null) {
                chave = '$nova';
                unawaited(aoReceberChave(chave!));
              }
              if (!pronto.isCompleted) pronto.complete(true);
            case 'ms.channel.unauthorized' || 'ms.channel.timeOut':
              if (!pronto.isCompleted) pronto.complete(false);
            case 'ms.remote.imeStart':
              pedindoTexto = true;
              avisar();
            case 'ms.remote.imeEnd':
              pedindoTexto = false;
              avisar();
            case 'ed.installedApp.get':
              final lista = (dados as Map?)?['data'] as List? ?? const [];
              apps = [for (final a in lista.cast<Map<dynamic, dynamic>>()) AppTv('${a['appId']}', '${a['name']}')];
              avisar();
          }
        },
        onDone: () {
          if (!pronto.isCompleted) pronto.complete(false);
          _caiu();
        },
        onError: (_) => _caiu(),
      );
    } catch (_) {
      _caiu();
      return;
    }
    final aceito = await pronto.future.timeout(const Duration(seconds: 40), onTimeout: () => false);
    esperandoAceite = false;
    if (!aceito) {
      await _canal?.close();
      _caiu();
      return;
    }
    energia = Energia.ligada;
    faltaPermissao = false;
    avisar();
    _canal?.add(
      jsonEncode({
        'method': 'ms.channel.emit',
        'params': {'event': 'ed.installedApp.get', 'to': 'host'},
      }),
    );
  }

  void _caiu() {
    _canal = null;
    if (fechado) return;
    esperandoAceite = false;
    pedindoTexto = false;
    energia = Energia.desligada;
    avisar();
    _tentar?.cancel();
    // Sem permissão, tentar de novo faria a TV perguntar sem parar.
    _tentar = Timer(const Duration(seconds: 10), chave == null ? espiar : conectar);
  }

  Future<void> _remoto(Map<String, String> params) async {
    final canal = _canal;
    if (canal == null) throw const FalhaControle('A TV está desligada.');
    canal.add(jsonEncode({'method': 'ms.remote.control', 'params': params}));
  }

  Future<void> _botao(String nome) => _remoto({'Cmd': 'Click', 'DataOfCmd': nome, 'Option': 'false', 'TypeOfRemote': 'SendRemoteKey'});

  @override
  Future<void> espiar() async {
    if (chave != null || _canal != null || fechado) return;
    faltaPermissao = await portaAberta(ip, 8002);
    if (_canal == null) avisar();
  }

  @override
  Future<void> ligar() async {
    if (_canal != null) return _botao('KEY_POWER');
    if (mac == null) throw const FalhaControle('Não sei o endereço de rede dessa TV pra acordar ela.');
    energia = Energia.conectando;
    avisar();
    for (var i = 0; i < 9 && _canal == null && !fechado; i++) {
      if (i % 3 == 0) await acordar(mac!, ip: ip);
      await Future<void>.delayed(const Duration(seconds: 1));
      await conectar();
    }
    if (_canal == null) throw const FalhaControle('A TV não acordou.');
  }

  @override
  Future<void> desligar() => _botao('KEY_POWER');

  static const _botoes = {
    Tecla.cima: 'KEY_UP',
    Tecla.baixo: 'KEY_DOWN',
    Tecla.esquerda: 'KEY_LEFT',
    Tecla.direita: 'KEY_RIGHT',
    Tecla.ok: 'KEY_ENTER',
    Tecla.voltar: 'KEY_RETURN',
    Tecla.inicio: 'KEY_HOME',
    Tecla.menu: 'KEY_MENU',
    Tecla.volumeMais: 'KEY_VOLUP',
    Tecla.volumeMenos: 'KEY_VOLDOWN',
    Tecla.canalMais: 'KEY_CHUP',
    Tecla.canalMenos: 'KEY_CHDOWN',
    Tecla.tocar: 'KEY_PLAY',
    Tecla.pausar: 'KEY_PAUSE',
    Tecla.recuar: 'KEY_REWIND',
    Tecla.avancar: 'KEY_FF',
  };

  @override
  Future<void> tecla(Tecla t) => _botao(_botoes[t]!);

  @override
  Future<void> alternarMudo() async {
    await _botao('KEY_MUTE');
    mudo = !mudo;
    avisar();
  }

  @override
  Future<void> digitar(String texto) => _remoto({'Cmd': base64Encode(utf8.encode(texto)), 'DataOfCmd': 'base64', 'TypeOfRemote': 'SendInputString'});
  @override
  Future<void> apagarLetra() => _botao('KEY_BACK_MHP');
  @override
  Future<void> confirmarTexto() => _remoto({'TypeOfRemote': 'SendInputEnd'});

  @override
  Future<void> abrirApp(String id) async {
    final canal = _canal;
    if (canal == null) throw const FalhaControle('A TV está desligada.');
    canal.add(
      jsonEncode({
        'method': 'ms.channel.emit',
        'params': {
          'event': 'ed.apps.launch',
          'to': 'host',
          'data': {'appId': id, 'action_type': 'DEEP_LINK'},
        },
      }),
    );
  }

  @override
  void soltar() {
    _tentar?.cancel();
    unawaited(_canal?.close());
    _canal = null;
  }
}
