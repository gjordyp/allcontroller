import 'dart:async';

import 'package:http/http.dart' as http;

import '../servicos/acordar.dart';
import 'controle_tv.dart';

/// TVs com Roku (AOC, TCL, Philco Roku...), pela porta 8060.
class ControleRoku extends ControleTv {
  ControleRoku({required this.ip, this.mac});

  final String ip;
  final String? mac;
  Timer? _ronda;

  Uri _url(String caminho) => Uri.parse('http://$ip:8060/$caminho');

  Future<String> _ler(String caminho) async {
    final r = await http.get(_url(caminho)).timeout(const Duration(seconds: 2));
    if (r.statusCode != 200) throw FalhaControle('A TV respondeu ${r.statusCode}.');
    return r.body;
  }

  Future<void> _mandar(String caminho) async {
    try {
      final r = await http.post(_url(caminho)).timeout(const Duration(seconds: 3));
      if (r.statusCode == 403) {
        throw const FalhaControle('Libera na TV: Configurações > Sistema > Avançado > Controle por apps móveis.');
      }
      if (r.statusCode >= 400) throw FalhaControle('A TV respondeu ${r.statusCode}.');
    } on FalhaControle {
      rethrow;
    } catch (_) {
      throw const FalhaControle('A TV não respondeu.');
    }
  }

  @override
  Future<void> conectar() async {
    _ronda ??= Timer.periodic(const Duration(seconds: 5), (_) => unawaited(conectar()));
    try {
      final info = await _ler('query/device-info');
      energia = info.contains('<power-mode>PowerOn<') ? Energia.ligada : Energia.desligada;
      if (energia == Energia.ligada) {
        appAtual = RegExp(r'<app id="(\d+)"').firstMatch(await _ler('query/active-app'))?.group(1);
        if (apps.isEmpty) {
          apps = [
            for (final m in RegExp(r'<app id="([^"]+)"[^>]*>([^<]+)</app>').allMatches(await _ler('query/apps')))
              AppTv(m[1]!, m[2]!.replaceAll('&amp;', '&'), icone: _url('query/icon/${m[1]}')),
          ];
          entradas = [
            for (final a in apps)
              if (a.id.startsWith('tvinput.')) EntradaTv(a.id, a.nome),
          ];
        }
      }
    } catch (_) {
      energia = Energia.desligada;
    }
    avisar();
  }

  @override
  Future<void> ligar() async {
    if (mac != null) await acordar(mac!, ip: ip);
    await _mandar('keypress/PowerOn');
    await conectar();
  }

  @override
  Future<void> desligar() async {
    await _mandar('keypress/PowerOff');
    energia = Energia.desligada;
    avisar();
  }

  static const _botoes = {
    Tecla.cima: 'Up',
    Tecla.baixo: 'Down',
    Tecla.esquerda: 'Left',
    Tecla.direita: 'Right',
    Tecla.ok: 'Select',
    Tecla.voltar: 'Back',
    Tecla.inicio: 'Home',
    Tecla.menu: 'Info',
    Tecla.volumeMais: 'VolumeUp',
    Tecla.volumeMenos: 'VolumeDown',
    Tecla.canalMais: 'ChannelUp',
    Tecla.canalMenos: 'ChannelDown',
    Tecla.tocar: 'Play',
    Tecla.pausar: 'Play',
    Tecla.recuar: 'Rev',
    Tecla.avancar: 'Fwd',
  };

  @override
  Future<void> tecla(Tecla t) => _mandar('keypress/${_botoes[t]}');

  @override
  Future<void> alternarMudo() async {
    await _mandar('keypress/VolumeMute');
    mudo = !mudo;
    avisar();
  }

  @override
  Future<void> digitar(String texto) async {
    for (final letra in texto.runes) {
      await _mandar('keypress/Lit_${Uri.encodeComponent(String.fromCharCode(letra))}');
    }
  }

  @override
  Future<void> apagarLetra() => _mandar('keypress/Backspace');
  @override
  Future<void> confirmarTexto() => _mandar('keypress/Enter');
  @override
  Future<void> abrirApp(String id) => _mandar('launch/$id');
  @override
  Future<void> abrirEntrada(String id) => _mandar('launch/$id');
  @override
  void soltar() => _ronda?.cancel();
}
