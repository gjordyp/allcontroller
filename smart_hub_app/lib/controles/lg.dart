import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../servicos/acordar.dart';
import 'controle_tv.dart';

/// TV LG com webOS, pela porta segura 3001 (SSAP).
class ControleLg extends ControleTv {
  ControleLg({required this.ip, this.mac, this.chave, required this.aoReceberChave, required this.aoDescobrirMac});

  final String ip;
  String? mac;
  String? chave;
  final Future<void> Function(String chave) aoReceberChave;
  final Future<void> Function(String mac) aoDescobrirMac;

  WebSocket? _canal;
  WebSocket? _ponteiro;
  Future<void>? _conectando;
  Timer? _tentar;
  int _numero = 0;
  final _esperas = <String, Completer<Map<String, dynamic>>>{};
  final _ouvintes = <String, void Function(Map<String, dynamic>)>{};

  @override
  bool get volumeExato => true;
  @override
  bool get temPonteiro => true;

  /// A TV usa certificado próprio; ele só é aceito no endereço dela.
  HttpClient _cliente() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..badCertificateCallback = (_, host, _) => host == ip;

  @override
  Future<void> conectar() => _conectando ??= _conectar().whenComplete(() => _conectando = null);

  Future<void> _conectar() async {
    if (_canal != null || fechado) return;
    _tentar?.cancel();
    WebSocket canal;
    try {
      canal = await WebSocket.connect('wss://$ip:3001', customClient: _cliente()).timeout(const Duration(seconds: 4));
    } catch (_) {
      _caiu();
      return;
    }
    if (fechado) {
      unawaited(canal.close());
      return;
    }
    canal.pingInterval = const Duration(seconds: 5);
    _canal = canal;
    final registro = Completer<bool>();
    canal.listen(
      (m) => _recebeu(m, registro),
      onError: (_) => _caiu(canal),
      onDone: () {
        if (!registro.isCompleted) registro.complete(false);
        _caiu(canal);
      },
    );
    canal.add(
      jsonEncode({
        'id': 'registro',
        'type': 'register',
        'payload': {
          'forcePairing': false,
          'pairingType': 'PROMPT',
          'client-key': ?chave,
          'manifest': {'manifestVersion': 1, 'appVersion': '1.1', 'permissions': _permissoes},
        },
      }),
    );
    final aceito = await registro.future.timeout(const Duration(seconds: 60), onTimeout: () => false);
    esperandoAceite = false;
    if (!aceito) {
      await canal.close();
      _caiu(canal);
      return;
    }
    energia = Energia.ligada;
    faltaPermissao = false;
    avisar();
    _assinar();
  }

  void _recebeu(dynamic bruto, Completer<bool> registro) {
    final m = jsonDecode(bruto as String) as Map<String, dynamic>;
    final id = '${m['id']}';
    final corpo = (m['payload'] as Map?)?.cast<String, dynamic>() ?? const {};
    if (id == 'registro') {
      if (m['type'] == 'registered') {
        final nova = corpo['client-key'] as String?;
        if (nova != null && nova != chave) {
          chave = nova;
          unawaited(aoReceberChave(nova));
        }
        if (!registro.isCompleted) registro.complete(true);
      } else if (m['type'] == 'error') {
        if (!registro.isCompleted) registro.complete(false);
      } else if (corpo['pairingType'] == 'PROMPT') {
        esperandoAceite = true;
        avisar();
      }
      return;
    }
    final espera = _esperas.remove(id);
    if (m['type'] == 'error') {
      espera?.completeError(FalhaControle('A TV recusou: ${m['error']}'));
      return;
    }
    espera?.complete(corpo);
    _ouvintes[id]?.call(corpo);
  }

  void _caiu([WebSocket? qual]) {
    if (qual != null && qual != _canal) return;
    _canal = null;
    unawaited(_ponteiro?.close());
    _ponteiro = null;
    _ouvintes.clear();
    for (final e in _esperas.values) {
      if (!e.isCompleted) e.completeError(const FalhaControle('A TV saiu da rede.'));
    }
    _esperas.clear();
    if (fechado) return;
    esperandoAceite = false;
    pedindoTexto = false;
    energia = Energia.desligada;
    avisar();
    _tentar?.cancel();
    // Sem permissão, tentar de novo faria a TV perguntar sem parar.
    _tentar = Timer(const Duration(seconds: 8), chave == null ? espiar : conectar);
  }

  Future<Map<String, dynamic>> _pedir(String uri, [Map<String, dynamic>? corpo]) {
    final canal = _canal;
    if (canal == null) return Future.error(const FalhaControle('A TV está desligada.'));
    final id = 'p${_numero++}';
    final espera = _esperas[id] = Completer();
    canal.add(jsonEncode({'id': id, 'type': 'request', 'uri': 'ssap://$uri', 'payload': ?corpo}));
    return espera.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _esperas.remove(id);
        throw const FalhaControle('A TV não respondeu.');
      },
    );
  }

  void _ouvir(String uri, void Function(Map<String, dynamic>) quando) {
    final id = 'o${_numero++}';
    _ouvintes[id] = quando;
    _canal?.add(jsonEncode({'id': id, 'type': 'subscribe', 'uri': 'ssap://$uri'}));
  }

  void _assinar() {
    _ouvir('audio/getVolume', (c) {
      final dentro = (c['volumeStatus'] as Map?)?.cast<String, dynamic>() ?? c;
      volume = (dentro['volume'] as num?)?.toInt() ?? volume;
      mudo = (dentro['muteStatus'] ?? dentro['muted'] ?? dentro['mute'] ?? mudo) as bool;
      avisar();
    });
    _ouvir('com.webos.service.tvpower/power/getPowerState', (c) {
      final estado = '${c['state']}';
      if (estado == 'null') return;
      final ligada = estado == 'Active' || estado == 'Screen Saver' || estado == 'Screen Off';
      energia = ligada ? Energia.ligada : Energia.desligada;
      avisar();
    });
    _ouvir('com.webos.applicationManager/getForegroundAppInfo', (c) {
      appAtual = c['appId'] as String?;
      avisar();
    });
    _ouvir('com.webos.service.ime/registerRemoteKeyboard', (c) {
      final campo = c['currentWidget'] as Map?;
      if (campo == null) return;
      pedindoTexto = campo['focus'] == true;
      pedindoSenha = '${campo['contentType']}'.contains('password') || campo['hiddenText'] == true;
      avisar();
    });
    unawaited(_carregar());
  }

  Future<void> _carregar() async {
    Future<void> tentar(Future<void> Function() f) async {
      try {
        await f();
      } on FalhaControle {
        // Modelo sem esse recurso: o resto do controle continua valendo.
      }
    }

    await Future.wait([
      tentar(_abrirPonteiro),
      tentar(() async {
        final c = await _pedir('com.webos.applicationManager/listLaunchPoints');
        apps = [
          for (final a in (c['launchPoints'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
            if (a['id'] != null && a['title'] != null)
              AppTv(
                '${a['id']}',
                '${a['title']}',
                icone: Uri.tryParse('${a['largeIcon'] ?? a['icon'] ?? ''}'),
                cor: _cor(a['iconColor'] ?? a['bgColor']),
              ),
        ];
        avisar();
      }),
      tentar(() async {
        final c = await _pedir('tv/getExternalInputList');
        entradas = [
          for (final e in (c['devices'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
            EntradaTv('${e['id']}', '${e['label'] ?? e['id']}', conectada: e['connected'] == true),
        ];
        avisar();
      }),
      if (mac == null)
        tentar(() async {
          final c = await _pedir('com.webos.service.connectionmanager/getinfo');
          final achado = (c['wifiInfo'] as Map?)?['macAddress'] ?? (c['wiredInfo'] as Map?)?['macAddress'];
          if (achado != null) {
            mac = '$achado';
            await aoDescobrirMac(mac!);
          }
        }),
    ]);
  }

  static int? _cor(Object? hex) {
    final t = '${hex ?? ''}'.replaceFirst('#', '');
    final v = t.length == 6 ? int.tryParse(t, radix: 16) : null;
    return v == null ? null : 0xFF000000 | v;
  }

  Future<void> _abrirPonteiro() async {
    final c = await _pedir('com.webos.service.networkinput/getPointerInputSocket');
    final caminho = Uri.parse(c['socketPath'] as String);
    if (caminho.host != ip) throw const FalhaControle('Endereço estranho do ponteiro.');
    try {
      final p = await WebSocket.connect('$caminho', customClient: _cliente()).timeout(const Duration(seconds: 4));
      p.listen((_) {}, onDone: () => _ponteiro = null, onError: (_) => _ponteiro = null);
      _ponteiro = p;
    } on Exception {
      throw const FalhaControle('Sem ponteiro.');
    }
  }

  @override
  Future<void> espiar() async {
    if (chave != null || _canal != null || fechado) return;
    faltaPermissao = await portaAberta(ip, 3001);
    if (_canal == null) avisar();
  }

  @override
  Future<void> ligar() async {
    if (_canal != null && energia == Energia.ligada) return;
    final alvo = mac;
    if (alvo == null) {
      throw const FalhaControle('Conecta uma vez com a TV ligada pra eu aprender a acordar ela.');
    }
    energia = Energia.conectando;
    avisar();
    // Ligando do zero, a LG leva até uns 45 segundos pra atender.
    final relogio = Stopwatch()..start();
    var proximoSinal = 0;
    while (relogio.elapsed.inSeconds < 60 && !fechado) {
      if (relogio.elapsed.inSeconds >= proximoSinal) {
        proximoSinal += 8;
        await acordar(alvo, ip: ip);
      }
      await Future<void>.delayed(const Duration(seconds: 1));
      await conectar();
      if (_canal != null) return;
      energia = Energia.conectando;
      avisar();
    }
    energia = Energia.desligada;
    avisar();
    throw const FalhaControle(
      'A TV não respondeu. Se ela está ligada, é o Wi-Fi que não deixa o celular chegar nela: religa o roteador. Se está desligada, confere a tomada.',
    );
  }

  @override
  Future<void> desligar() async {
    await _pedir('system/turnOff');
    energia = Energia.desligada;
    avisar();
  }

  static const _botoes = {
    Tecla.cima: 'UP',
    Tecla.baixo: 'DOWN',
    Tecla.esquerda: 'LEFT',
    Tecla.direita: 'RIGHT',
    Tecla.ok: 'ENTER',
    Tecla.voltar: 'BACK',
    Tecla.inicio: 'HOME',
    Tecla.menu: 'MENU',
    Tecla.volumeMais: 'VOLUMEUP',
    Tecla.volumeMenos: 'VOLUMEDOWN',
    Tecla.canalMais: 'CHANNELUP',
    Tecla.canalMenos: 'CHANNELDOWN',
    Tecla.tocar: 'PLAY',
    Tecla.pausar: 'PAUSE',
    Tecla.recuar: 'REWIND',
    Tecla.avancar: 'FASTFORWARD',
  };

  @override
  Future<void> tecla(Tecla t) async {
    if (_ponteiro == null) await _abrirPonteiro();
    _ponteiro?.add('type:button\nname:${_botoes[t]}\n\n');
  }

  @override
  Future<void> definirVolume(int v) async {
    volume = v;
    avisar();
    await _pedir('audio/setVolume', {'volume': v});
  }

  @override
  Future<void> alternarMudo() async {
    mudo = !mudo;
    avisar();
    await _pedir('audio/setMute', {'mute': mudo});
  }

  @override
  void mover(double dx, double dy) => _ponteiro?.add('type:move\ndx:${dx.round()}\ndy:${dy.round()}\ndown:0\n\n');
  @override
  void rolar(double dy) => _ponteiro?.add('type:scroll\ndx:0\ndy:${dy.round()}\n\n');
  @override
  void clicar() => _ponteiro?.add('type:click\n\n');

  @override
  Future<void> digitar(String texto) => _pedir('com.webos.service.ime/insertText', {'text': texto, 'replace': 0});
  @override
  Future<void> apagarLetra() => apagarLetras(1);
  @override
  Future<void> apagarLetras(int quantas) => _pedir('com.webos.service.ime/deleteCharacters', {'count': quantas});
  @override
  bool get escreveAoVivo => true;

  // O YouTube desenha o próprio teclado e ignora o da LG: a busca vai pronta no endereço.
  static const _youtube = 'youtube.leanback.v4';
  @override
  String? get buscaEm => appAtual == _youtube ? 'YouTube' : null;
  @override
  Future<void> buscar(String texto) => _pedir('system.launcher/launch', {
    'id': _youtube,
    'params': {'contentTarget': 'https://www.youtube.com/tv?q=${Uri.encodeComponent(texto)}'},
  });
  @override
  Future<void> confirmarTexto() => _pedir('com.webos.service.ime/sendEnterKey');
  @override
  Future<void> abrirApp(String id) => _pedir('system.launcher/launch', {'id': id});
  @override
  Future<void> abrirEntrada(String id) => _pedir('tv/switchInput', {'inputId': id});

  @override
  void soltar() {
    _tentar?.cancel();
    unawaited(_ponteiro?.close());
    unawaited(_canal?.close());
    _canal = null;
  }

  static const _permissoes = [
    'LAUNCH',
    'LAUNCH_WEBAPP',
    'APP_TO_APP',
    'CLOSE',
    'CONTROL_AUDIO',
    'CONTROL_DISPLAY',
    'CONTROL_INPUT_JOYSTICK',
    'CONTROL_INPUT_MEDIA_PLAYBACK',
    'CONTROL_INPUT_TEXT',
    'CONTROL_INPUT_TV',
    'CONTROL_MOUSE_AND_KEYBOARD',
    'CONTROL_POWER',
    'CONTROL_TV_SCREEN',
    'READ_APP_STATUS',
    'READ_CURRENT_CHANNEL',
    'READ_INPUT_DEVICE_LIST',
    'READ_INSTALLED_APPS',
    'READ_NETWORK_STATE',
    'READ_POWER_STATE',
    'READ_RUNNING_APPS',
    'READ_TV_CHANNEL_LIST',
  ];
}
