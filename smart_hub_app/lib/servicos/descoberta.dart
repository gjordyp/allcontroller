import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';

import '../modelos/aparelho.dart';

/// Procura TVs e ar-condicionado na rede: SSDP, anúncio da Tuya e varredura das portas conhecidas.
class Descoberta {
  static const _canal = MethodChannel('com.smarthub.smart_hub_app/network');
  static final _chaveTuya = Uint8List.fromList(md5.convert(utf8.encode('yGAdlopoPVldABfn')).bytes);

  final _saida = StreamController<Aparelho>.broadcast();
  final _soquetes = <RawDatagramSocket>[];
  final _vistos = <String>{};
  final _verificando = <String>{};
  final _ipsLg = <String>{};
  Timer? _repete;
  bool _fechada = false;

  Stream<Aparelho> get achados => _saida.stream;

  /// Termina quando a varredura acaba; os anúncios da Tuya seguem chegando até [fechar].
  Future<void> procurar() async {
    try {
      await _canal.invokeMethod<void>('acquireMulticastLock');
    } catch (_) {
      // Sem a trava o SSDP pode falhar, mas a varredura de portas cobre.
    }
    final meu = await _meuIp();
    await Future.wait([_ouvirTuya(), _ssdp(meu)]);
    if (meu != null) await _varrer(meu);
  }

  Future<void> procurarEm(String ip) => _examinar(ip, prazo: const Duration(seconds: 2));

  void _achou(Aparelho a) {
    if (_fechada || !_vistos.add(a.id)) return;
    _saida.add(a);
  }

  Future<void> _ouvirTuya() async {
    for (final porta in const [6666, 6667]) {
      try {
        final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, porta, reuseAddress: true);
        _soquetes.add(s);
        s.listen((e) {
          final d = e == RawSocketEvent.read ? s.receive() : null;
          if (d == null) return;
          final dados = lerAnuncioTuya(d.data);
          final id = dados?['gwId'] ?? dados?['devId'];
          if (id == null) return;
          _achou(Aparelho(id: '$id', nome: 'Ar-condicionado', marca: Marca.tuya, ip: d.address.address, versaoTuya: '${dados?['version'] ?? '3.3'}'));
        });
      } on SocketException {
        // Porta ocupada por outro app Tuya aberto.
      }
    }
  }

  static Map<String, dynamic>? lerAnuncioTuya(Uint8List dados) {
    Map<String, dynamic>? json(String t) {
      final i = t.indexOf('{'), f = t.lastIndexOf('}');
      if (i < 0 || f < i) return null;
      try {
        return (jsonDecode(t.substring(i, f + 1)) as Map).cast<String, dynamic>();
      } catch (_) {
        return null;
      }
    }

    final aberto = json(utf8.decode(dados, allowMalformed: true));
    if (aberto != null) return aberto;
    if (dados.length < 44) return null;
    try {
      final corpo = dados.sublist(20, dados.length - 8);
      final cifra = enc.Encrypter(enc.AES(enc.Key(_chaveTuya), mode: enc.AESMode.ecb));
      return json(utf8.decode(cifra.decryptBytes(enc.Encrypted(corpo)), allowMalformed: true));
    } catch (_) {
      return null;
    }
  }

  /// IP deste celular na rede de casa. Com VPN o sistema pode não contar: procura nas placas.
  static Future<String?> _meuIp() async {
    try {
      final ip = await NetworkInfo().getWifiIP();
      if (ip != null && ip != '0.0.0.0') return ip;
    } catch (_) {
      // Segue pro plano B.
    }
    final placas = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final ips = [
      for (final p in placas)
        for (final a in p.addresses)
          if (RegExp(r'^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(a.address)) (p.name.toLowerCase(), a.address),
    ];
    // 192.168 com nome de Wi-Fi ou cabo primeiro; máquina virtual e VPN por último.
    int nota((String, String) x) =>
        (RegExp('wlan|wi-?fi|eth').hasMatch(x.$1) ? 0 : 2) +
        (x.$2.startsWith('192.168.') ? 0 : 1) +
        (RegExp('virtual|vethernet|tun|wsl').hasMatch(x.$1) ? 6 : 0);
    ips.sort((a, b) => nota(a).compareTo(nota(b)));
    return ips.firstOrNull?.$2;
  }

  Future<void> _ssdp(String? meu) async {
    try {
      final s = await RawDatagramSocket.bind(meu == null ? InternetAddress.anyIPv4 : InternetAddress(meu), 0);
      s.broadcastEnabled = true;
      _soquetes.add(s);
      s.listen((e) {
        final d = e == RawSocketEvent.read ? s.receive() : null;
        if (d == null) return;
        final bruto = utf8.decode(d.data, allowMalformed: true);
        final t = bruto.toLowerCase();
        final onde = Uri.tryParse(RegExp(r'location:\s*(\S+)', caseSensitive: false).firstMatch(bruto)?.group(1) ?? '');
        if (onde != null && t.contains('webos-second-screen') && !_ipsLg.contains(d.address.address)) {
          unawaited(_lgAnunciada(d.address.address, onde));
        } else if (t.contains('samsung') || t.contains('roku')) {
          unawaited(_examinar(d.address.address, prazo: const Duration(seconds: 2)));
        }
      });
      void perguntar() {
        for (final alvo in const ['ssdp:all', 'roku:ecp', 'urn:lge-com:service:webos-second-screen:1']) {
          try {
            s.send(
              utf8.encode('M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: $alvo\r\n\r\n'),
              InternetAddress('239.255.255.250'),
              1900,
            );
          } on SocketException {
            return;
          }
        }
      }

      perguntar();
      _repete = Timer.periodic(const Duration(seconds: 3), (_) => perguntar());
    } on SocketException {
      // Rede sem multicast: a varredura de portas resolve.
    }
  }

  Future<void> _varrer(String meu) async {
    final base = meu.substring(0, meu.lastIndexOf('.'));
    final fila = [for (var i = 1; i < 255; i++) '$base.$i']..remove(meu);
    var proximo = 0;
    await Future.wait(
      List.generate(48, (_) async {
        while (proximo < fila.length && !_fechada) {
          await _examinar(fila[proximo++]);
        }
      }),
    );
  }

  Future<bool> _aberta(String ip, int porta, Duration prazo) async {
    try {
      (await Socket.connect(ip, porta, timeout: prazo)).destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _examinar(String ip, {Duration prazo = const Duration(milliseconds: 500)}) async {
    if (!_verificando.add(ip)) return;
    try {
      final portas = await Future.wait([
        for (final p in const [3001, 8060, 8001]) _aberta(ip, p, prazo),
      ]);
      if (portas[0]) await _lg(ip);
      if (portas[1]) await _roku(ip);
      if (portas[2]) await _samsung(ip);
    } finally {
      _verificando.remove(ip);
    }
  }

  Future<String?> _ler(String url) async {
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 2));
      return r.statusCode == 200 ? utf8.decode(r.bodyBytes, allowMalformed: true) : null;
    } catch (_) {
      return null;
    }
  }

  static String? marcaXml(String xml, String nome) {
    final v = RegExp('<$nome>([^<]*)</$nome>').firstMatch(xml)?.group(1)?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  /// A LG conta nome e identidade fixa na descrição que ela anuncia por SSDP.
  Future<void> _lgAnunciada(String ip, Uri descricao) async {
    if (descricao.host != ip) return;
    final xml = await _ler('$descricao');
    final id = xml == null ? null : marcaXml(xml, 'UDN');
    if (id == null) return;
    _ipsLg.add(ip);
    _achou(Aparelho(id: id, nome: _limpo(marcaXml(xml!, 'friendlyName')), marca: Marca.lg, ip: ip, modelo: marcaXml(xml, 'modelNumber')));
  }

  /// Achada só pela porta: espera o anúncio, que traz nome e identidade.
  Future<void> _lg(String ip) async {
    for (var i = 0; i < 12 && !_ipsLg.contains(ip); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (!_ipsLg.contains(ip)) _achou(Aparelho(id: 'lg:$ip', nome: 'TV LG', marca: Marca.lg, ip: ip));
  }

  static String _limpo(String? nome) {
    final t = (nome ?? '').replaceAll(RegExp(r'^\[LG\]\s*|webOS TV\s*', caseSensitive: false), '').trim();
    return t.isEmpty ? 'TV LG' : 'LG $t';
  }

  Future<void> _roku(String ip) async {
    final xml = await _ler('http://$ip:8060/query/device-info');
    if (xml == null) return;
    final modelo = marcaXml(xml, 'model-name');
    _achou(
      Aparelho(
        id: 'roku:${marcaXml(xml, 'serial-number') ?? ip}',
        nome: marcaXml(xml, 'user-device-name') ?? '${marcaXml(xml, 'vendor-name') ?? 'Roku'} ${modelo ?? 'TV'}',
        marca: Marca.roku,
        ip: ip,
        mac: marcaXml(xml, 'wifi-mac') ?? marcaXml(xml, 'ethernet-mac'),
        modelo: modelo,
      ),
    );
  }

  Future<void> _samsung(String ip) async {
    final t = await _ler('http://$ip:8001/api/v2/');
    if (t == null) return;
    try {
      final d = ((jsonDecode(t) as Map)['device'] as Map).cast<String, dynamic>();
      _achou(
        Aparelho(
          id: '${d['duid'] ?? d['id'] ?? 'samsung:$ip'}',
          nome: '${d['name'] ?? 'TV Samsung'}'.replaceFirst('[TV] ', ''),
          marca: Marca.samsung,
          ip: ip,
          mac: d['wifiMac'] as String?,
          modelo: d['modelName'] as String?,
        ),
      );
    } catch (_) {
      // Outro aparelho usando a mesma porta.
    }
  }

  void fechar() {
    _fechada = true;
    _repete?.cancel();
    for (final s in _soquetes) {
      s.close();
    }
    unawaited(_canal.invokeMethod<void>('releaseMulticastLock').catchError((_) {}));
    unawaited(_saida.close());
  }
}
