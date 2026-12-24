import 'dart:io';

/// Manda o sinal de ligar pela rede (Wake-on-LAN) pro MAC da TV.
Future<void> acordar(String mac, {String? ip}) async {
  final limpo = mac.replaceAll(RegExp('[^0-9A-Fa-f]'), '');
  if (limpo.length != 12) throw ArgumentError('MAC inválido');
  final bytes = [for (var i = 0; i < 12; i += 2) int.parse(limpo.substring(i, i + 2), radix: 16)];
  final pacote = [...List.filled(6, 0xFF), for (var i = 0; i < 16; i++) ...bytes];
  final destinos = <String>{
    '255.255.255.255',
    if (ip != null) ...{'${ip.substring(0, ip.lastIndexOf('.'))}.255', ip},
  };
  final soquete = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    soquete.broadcastEnabled = true;
    for (var volta = 0; volta < 3; volta++) {
      for (final destino in destinos) {
        for (final porta in const [9, 7]) {
          try {
            soquete.send(pacote, InternetAddress(destino), porta);
          } on SocketException {
            // Uma rota bloqueada não pode impedir as outras.
          }
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  } finally {
    soquete.close();
  }
}
