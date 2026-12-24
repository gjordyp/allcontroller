import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

/// Erro de protocolo/dispositivo Tuya, com mensagem pronta para a UI.
class TuyaException implements Exception {
  final String message;
  final int? code;

  TuyaException(this.message, {this.code});

  @override
  String toString() => message;
}

/// Cliente Tuya Local (LAN) para ar-condicionado Philco e afins.
///
/// Implementa o protocolo binário da Tuya com socket TCP persistente:
/// - 3.1/3.2/3.3: AES-128-ECB com a `localKey` em ASCII.
/// - 3.4: negociação de chave de sessão + HMAC-SHA256.
/// - 3.5: não suportado (usa AES-GCM/prefixo 6699); retorna erro explícito.
///
/// Comandos principais: 0x0A (status), 0x07 (controle 3.1–3.3),
/// 0x0D (controle 3.4+), 0x09 (heartbeat).
class TuyaLocalClient {
  final String ip;
  final String devId;
  final String localKey;
  final double protocolVersion;
  final int port;

  TuyaLocalClient({required this.ip, required this.devId, required this.localKey, this.protocolVersion = 3.3, this.port = 6668});

  Socket? _socket;
  StreamSubscription<Uint8List>? _subscription;
  final List<int> _incoming = <int>[];
  final Map<int, Completer<_TuyaFrame>> _pending = {};

  int _sequence = 0;
  bool _connected = false;
  bool _negotiating = false;
  Uint8List? _sessionKey;
  Timer? _heartbeatTimer;

  /// Comandos que não levam o cabeçalho de versão ("3.3"/"3.4" + 12 zeros).
  static const Set<int> _commandsWithoutProtocolHeader = {
    0x03, // SESS_KEY_NEG_START
    0x04, // SESS_KEY_NEG_RESP
    0x05, // SESS_KEY_NEG_FINISH
    0x09, // HEART_BEAT
    0x0A, // DP_QUERY
    0x10, // DP_QUERY_NEW
    0x12, // UPDATEDPS
    0x40, // LAN_EXT_STREAM
  };

  bool get isConnected => _connected;

  Future<void> connect() async {
    if (_connected && _socket != null) return;
    if (protocolVersion >= 3.5) {
      throw TuyaException(
        'Protocolo Tuya 3.5 não é suportado localmente por este app. '
        'Use a versão 3.3/3.4 nas configurações do aparelho.',
      );
    }

    try {
      _socket = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
      _socket!.setOption(SocketOption.tcpNoDelay, true);
      _connected = true;
      _incoming.clear();

      _subscription = _socket!.listen(_onData, onError: _onSocketError, onDone: _onSocketDone, cancelOnError: false);

      if (protocolVersion >= 3.4) {
        await _negotiateSessionKey();
      }
      _startHeartbeat();
    } on TuyaException {
      await _closeSocket();
      rethrow;
    } catch (e) {
      await _closeSocket();
      throw TuyaException('Não foi possível conectar em $ip:$port. Verifique se a TV/ar está na mesma rede. ($e)');
    }
  }

  /// Consulta o status real e devolve o mapa de DPs (`{"1": true, "2": 22, ...}`).
  Future<Map<String, dynamic>> status() async {
    await connect();

    final int command;
    final Map<String, dynamic> payload;
    if (protocolVersion >= 3.4) {
      command = 0x10; // DP_QUERY_NEW
      payload = <String, dynamic>{};
    } else {
      command = 0x0A;
      payload = {'gwId': devId, 'devId': devId, 'uid': devId, 't': (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString()};
    }

    final frame = await _send(command, payload);
    final decoded = _decodeJson(frame);
    final dps = decoded['dps'] ?? decoded['data']?['dps'];
    if (dps is! Map) {
      throw TuyaException('O aparelho respondeu sem DPs. Confira devId/localKey/versão.');
    }
    return dps.map((key, value) => MapEntry(key.toString(), value));
  }

  /// Envia um ou mais DPs. Ex.: `{"1": true, "2": 22, "4": "cold"}`.
  Future<void> setDps(Map<String, dynamic> dps) async {
    await connect();

    final int command;
    final Map<String, dynamic> payload;
    if (protocolVersion >= 3.4) {
      command = 0x0D; // CONTROL_NEW
      payload = {
        'protocol': 5,
        't': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'data': {'dps': dps},
      };
    } else {
      command = 0x07; // CONTROL
      payload = {'devId': devId, 'uid': devId, 't': (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString(), 'dps': dps};
    }

    final frame = await _send(command, payload);
    final decoded = _decodeJson(frame);
    final err = decoded['Error'] ?? decoded['error'];
    if (err != null) {
      throw TuyaException('O aparelho recusou o comando: $err');
    }
  }

  Future<void> _startHeartbeat() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!_connected) return;
      unawaited(_sendHeartbeat());
    });
    await _sendHeartbeat();
  }

  Future<void> _sendHeartbeat() async {
    try {
      _writeFrame(0x09, jsonEncode(<String, dynamic>{'gwId': devId, 'devId': devId}));
    } catch (_) {
      // silencioso de propósito: o read loop detecta a queda
    }
  }

  Future<_TuyaFrame> _send(int command, Map<String, dynamic> payload) async {
    if (!_connected || _socket == null) {
      await connect();
    }

    final seq = _nextSequence();
    final completer = Completer<_TuyaFrame>();
    _pending[seq] = completer;

    try {
      _writeFrame(command, jsonEncode(payload), sequence: seq);
      return await completer.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          _pending.remove(seq);
          throw TuyaException('O aparelho não respondeu (timeout). Verifique IP, localKey e versão do protocolo.');
        },
      );
    } finally {
      _pending.remove(seq);
    }
  }

  void _writeFrame(int command, String plainJson, {int? sequence}) {
    final socket = _socket;
    if (socket == null) throw TuyaException('Socket Tuya não está conectado.');

    final seq = sequence ?? _nextSequence();
    final key = _sessionKey ?? Uint8List.fromList(utf8.encode(localKey));
    final needsHeader = !_commandsWithoutProtocolHeader.contains(command);
    final jsonBytes = Uint8List.fromList(utf8.encode(plainJson));

    Uint8List payload;
    if (protocolVersion == 3.1) {
      // 3.1: só o comando CONTROL (0x07) é criptografado, em Base64, com o
      // cabeçalho "3.1" + 16 hex do MD5. Consultas vão em JSON puro.
      if (command == 0x07) {
        final b64 = base64Encode(_aesEncrypt(key, jsonBytes));
        final digest = md5.convert(utf8.encode('data=$b64||lpv=3.1||$localKey')).toString();
        payload = Uint8List.fromList(utf8.encode('3.1${digest.substring(8, 24)}$b64'));
      } else {
        payload = jsonBytes;
      }
    } else if (protocolVersion < 3.4) {
      // 3.2/3.3: o cabeçalho fica FORA da criptografia.
      final encrypted = _aesEncrypt(key, jsonBytes);
      payload = needsHeader ? Uint8List.fromList([...utf8.encode('3.3'), ...List<int>.filled(12, 0), ...encrypted]) : encrypted;
    } else {
      // 3.4: o cabeçalho fica DENTRO da criptografia.
      final plain = needsHeader ? Uint8List.fromList([...utf8.encode('3.4'), ...List<int>.filled(12, 0), ...jsonBytes]) : jsonBytes;
      payload = _aesEncrypt(key, plain);
    }

    final useHmac = protocolVersion >= 3.4;
    final endLength = useHmac ? 36 : 8; // HMAC(32)+suffix(4) ou CRC(4)+suffix(4)
    final length = payload.length + endLength;

    final frame = BytesBuilder();
    frame.add([0x00, 0x00, 0x55, 0xAA]);
    frame.add(_uint32(seq));
    frame.add(_uint32(command));
    frame.add(_uint32(length));
    frame.add(payload);

    final beforeEnd = frame.toBytes();
    if (useHmac) {
      frame.add(Hmac(sha256, key).convert(beforeEnd).bytes);
    } else {
      frame.add(_uint32(_crc32(beforeEnd)));
    }
    frame.add([0x00, 0x00, 0xAA, 0x55]);

    socket.add(frame.toBytes());
  }

  void _onData(Uint8List data) {
    _incoming.addAll(data);

    while (true) {
      final start = _indexOfPrefix();
      if (start < 0) {
        if (_incoming.length > 3) {
          _incoming.removeRange(0, _incoming.length - 3);
        }
        return;
      }
      if (start > 0) _incoming.removeRange(0, start);

      if (_incoming.length < 16) return;

      final header = Uint8List.fromList(_incoming.sublist(0, 16));
      final length = _readUint32(header, 12);
      if (length < 8 || length > 1024 * 1024) {
        _incoming.removeRange(0, 4);
        continue;
      }

      final total = 16 + length;
      if (_incoming.length < total) return;

      final rawFrame = Uint8List.fromList(_incoming.sublist(0, total));
      _incoming.removeRange(0, total);

      final frame = _parseFrame(rawFrame);
      if (frame != null) _handleFrame(frame);
    }
  }

  int _indexOfPrefix() {
    for (var i = 0; i <= _incoming.length - 4; i++) {
      if (_incoming[i] == 0x00 && _incoming[i + 1] == 0x00 && _incoming[i + 2] == 0x55 && _incoming[i + 3] == 0xAA) {
        return i;
      }
    }
    return -1;
  }

  _TuyaFrame? _parseFrame(Uint8List frame) {
    final total = frame.length;
    if (total < 24) return null;
    if (frame[total - 4] != 0x00 || frame[total - 3] != 0x00 || frame[total - 2] != 0xAA || frame[total - 1] != 0x55) {
      return null;
    }

    final endLength = protocolVersion >= 3.4 ? 36 : 8;
    final payloadStart = 16 + 4; // header + retcode
    final payloadEnd = total - endLength;
    if (payloadEnd < payloadStart) return null;

    final key = _sessionKey ?? Uint8List.fromList(utf8.encode(localKey));
    if (protocolVersion >= 3.4) {
      final expected = Hmac(sha256, key).convert(frame.sublist(0, total - 36)).bytes;
      final received = frame.sublist(total - 36, total - 4);
      if (!_constantTimeEquals(expected, received)) {
        _failAll(TuyaException('HMAC inválido. localKey ou versão do protocolo estão errados.'));
        return null;
      }
    }

    final seq = _readUint32(frame, 4);
    final command = _readUint32(frame, 8);
    final retcode = _readUint32(frame, 16);
    var encrypted = frame.sublist(payloadStart, payloadEnd);

    // No 3.1 o payload pode vir em JSON puro ou "3.1" + 16 hex + Base64.
    // No 3.2/3.3 o cabeçalho "3.3" + 12 zeros vem FORA da criptografia.
    Uint8List plain = Uint8List(0);
    if (encrypted.isNotEmpty) {
      try {
        if (protocolVersion == 3.1) {
          if (encrypted.length > 19 && encrypted[0] == 0x33 && encrypted[1] == 0x2E && encrypted[2] == 0x31) {
            final b64 = utf8.decode(encrypted.sublist(19));
            plain = _aesDecrypt(key, Uint8List.fromList(base64Decode(b64)));
          } else {
            plain = encrypted;
          }
        } else {
          if (protocolVersion < 3.4 && encrypted.length >= 15 && encrypted[0] == 0x33 && encrypted[1] == 0x2E && encrypted[2] == 0x33) {
            encrypted = encrypted.sublist(15);
          }
          plain = _aesDecrypt(key, encrypted);
        }
      } catch (_) {
        _failAll(TuyaException('Não foi possível descriptografar a resposta. Confira a localKey e a versão (3.1/3.3/3.4).'));
        return null;
      }
    }

    return _TuyaFrame(sequence: seq, command: command, retcode: retcode, payload: plain);
  }

  void _handleFrame(_TuyaFrame frame) {
    // Handshake 3.4 tem tratamento próprio (cmd 4).
    final pending = _pending[frame.sequence];
    if (pending != null && !pending.isCompleted) {
      if (frame.retcode != 0) {
        pending.completeError(TuyaException('O aparelho devolveu erro ${frame.retcode}.'));
      } else {
        pending.complete(frame);
      }
    }
  }

  Future<void> _negotiateSessionKey() async {
    if (_negotiating) return;
    _negotiating = true;
    try {
      final realKey = Uint8List.fromList(utf8.encode(localKey));
      final localNonce = _randomBytes(16);

      final first = await _sendRaw(0x03, localNonce, key: realKey);
      if (first.command != 0x04) {
        throw TuyaException('Handshake Tuya 3.4 falhou (resposta ${first.command}).');
      }
      if (first.payload.length < 48) {
        throw TuyaException('Handshake Tuya 3.4 incompleto.');
      }

      final decrypted = first.payload; // _parseFrame já descriptografou com a chave real
      if (decrypted.length < 48) {
        throw TuyaException('Handshake Tuya 3.4 inválido.');
      }
      final remoteNonce = decrypted.sublist(0, 16);
      final receivedHmac = decrypted.sublist(16, 48);
      final expectedHmac = Hmac(sha256, realKey).convert(localNonce).bytes;
      if (!_constantTimeEquals(expectedHmac, receivedHmac)) {
        throw TuyaException('Handshake Tuya 3.4 com HMAC inválido. localKey errada?');
      }

      final finishHmac = Uint8List.fromList(Hmac(sha256, realKey).convert(remoteNonce).bytes);
      await _sendRaw(0x05, finishHmac, key: realKey, waitForResponse: false);

      final xor = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        xor[i] = localNonce[i] ^ remoteNonce[i];
      }
      _sessionKey = _aesEncrypt(realKey, xor, pad: false);
    } finally {
      _negotiating = false;
    }
  }

  Future<_TuyaFrame> _sendRaw(int command, Uint8List raw, {required Uint8List key, bool waitForResponse = true}) async {
    final seq = _nextSequence();
    final completer = Completer<_TuyaFrame>();
    if (waitForResponse) _pending[seq] = completer;

    final encrypted = _aesEncrypt(key, raw);
    final length = encrypted.length + 36; // HMAC + sufixo
    final frame = BytesBuilder();
    frame.add([0x00, 0x00, 0x55, 0xAA]);
    frame.add(_uint32(seq));
    frame.add(_uint32(command));
    frame.add(_uint32(length));
    frame.add(encrypted);
    final beforeEnd = frame.toBytes();
    frame.add(Hmac(sha256, key).convert(beforeEnd).bytes);
    frame.add([0x00, 0x00, 0xAA, 0x55]);

    _socket!.add(frame.toBytes());
    await _socket!.flush();

    if (!waitForResponse) {
      return _TuyaFrame(sequence: seq, command: command, retcode: 0, payload: Uint8List(0));
    }

    return completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () {
        _pending.remove(seq);
        throw TuyaException('Handshake Tuya 3.4 sem resposta.');
      },
    );
  }

  Map<String, dynamic> _decodeJson(_TuyaFrame frame) {
    if (frame.payload.isEmpty) return <String, dynamic>{};
    var bytes = frame.payload;

    // 3.3: o cabeçalho "3.3" vem fora da criptografia (já removido no envio),
    // mas alguns firmwares devolvem o "3.3" no payload descriptografado.
    if (bytes.length >= 3 && utf8.decode(bytes.sublist(0, 3), allowMalformed: true) == '3.3') {
      bytes = bytes.sublist(15);
    }
    if (bytes.length >= 3 && utf8.decode(bytes.sublist(0, 3), allowMalformed: true) == '3.4') {
      bytes = bytes.sublist(15);
    }

    final text = utf8.decode(bytes, allowMalformed: true).trim();
    if (text.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw TuyaException('Resposta inesperada do aparelho: $text');
    } catch (e) {
      if (e is TuyaException) rethrow;
      throw TuyaException('Resposta inválida do aparelho: $text');
    }
  }

  void _onSocketError(Object error) {
    _connected = false;
  }

  void _onSocketDone() {
    _connected = false;
    _failAll(TuyaException('Conexão com o aparelho foi encerrada.'));
  }

  void _failAll(Object error) {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    _pending.clear();
  }

  Future<void> disconnect() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _closeSocket();
  }

  Future<void> _closeSocket() async {
    _connected = false;
    _sessionKey = null;
    final socket = _socket;
    _socket = null;
    try {
      await socket?.flush().timeout(const Duration(seconds: 1));
    } catch (_) {}
    try {
      await socket?.close();
    } catch (_) {}
    _failAll(TuyaException('Conexão encerrada.'));
  }

  int _nextSequence() {
    _sequence = (_sequence + 1) & 0xFFFFFFFF;
    if (_sequence == 0) _sequence = 1;
    return _sequence;
  }

  Uint8List _aesEncrypt(Uint8List key, Uint8List data, {bool pad = true}) {
    final cipher = enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.ecb, padding: pad ? 'PKCS7' : null));
    return Uint8List.fromList(cipher.encryptBytes(data).bytes);
  }

  Uint8List _aesDecrypt(Uint8List key, Uint8List data) {
    final cipher = enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.ecb, padding: 'PKCS7'));
    return Uint8List.fromList(cipher.decryptBytes(enc.Encrypted(data)));
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => random.nextInt(256)));
  }

  static Uint8List _uint32(int value) => Uint8List.fromList([(value >> 24) & 0xFF, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF]);

  static int _readUint32(Uint8List data, int offset) => (data[offset] << 24) | (data[offset + 1] << 16) | (data[offset + 2] << 8) | data[offset + 3];

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static int _crc32(Uint8List data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc = crc >>> 1;
        }
      }
    }
    return ~crc & 0xFFFFFFFF;
  }
}

class _TuyaFrame {
  final int sequence;
  final int command;
  final int retcode;
  final Uint8List payload;

  _TuyaFrame({required this.sequence, required this.command, required this.retcode, required this.payload});
}
