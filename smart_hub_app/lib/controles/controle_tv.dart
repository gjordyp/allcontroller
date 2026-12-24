import 'dart:io';

import 'package:flutter/foundation.dart';

enum Energia { conectando, ligada, desligada }

enum Tecla {
  cima,
  baixo,
  esquerda,
  direita,
  ok,
  voltar,
  inicio,
  menu,
  volumeMais,
  volumeMenos,
  canalMais,
  canalMenos,
  tocar,
  pausar,
  recuar,
  avancar,
}

class AppTv {
  const AppTv(this.id, this.nome, {this.icone, this.cor});
  final String id;
  final String nome;
  final Uri? icone;
  final int? cor;
}

class EntradaTv {
  const EntradaTv(this.id, this.nome, {this.conectada = true});
  final String id;
  final String nome;
  final bool conectada;
}

class FalhaControle implements Exception {
  const FalhaControle(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

Future<bool> portaAberta(String ip, int porta, {Duration prazo = const Duration(seconds: 2)}) async {
  try {
    (await Socket.connect(ip, porta, timeout: prazo)).destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// O que toda TV sabe fazer, cada marca do seu jeito.
abstract class ControleTv extends ChangeNotifier {
  Energia energia = Energia.conectando;
  bool esperandoAceite = false;

  /// A TV está ligada e respondendo, mas ainda não deixou este celular mandar nela.
  bool faltaPermissao = false;
  int? volume;
  bool mudo = false;
  String? appAtual;
  List<AppTv> apps = const [];
  List<EntradaTv> entradas = const [];

  /// A TV está com um campo de texto dela aberto, esperando alguém escrever.
  bool pedindoTexto = false;
  bool pedindoSenha = false;

  bool get volumeExato => false;
  bool get temPonteiro => false;
  bool get temTeclado => true;

  /// O que a pessoa digita vai aparecendo na TV, letra por letra.
  bool get escreveAoVivo => false;

  /// App aberto que recebe a busca inteira de uma vez, sem usar o teclado da TV.
  String? get buscaEm => null;
  Future<void> buscar(String texto) async {}

  bool _fechado = false;
  bool get fechado => _fechado;

  void avisar() {
    if (!_fechado) notifyListeners();
  }

  AppTv? get aberto {
    for (final a in apps) {
      if (a.id == appAtual) return a;
    }
    return null;
  }

  Future<void> conectar();

  /// Vê se a TV está ligada sem fazer ela perguntar nada na tela.
  Future<void> espiar() async {}
  Future<void> ligar();
  Future<void> desligar();
  Future<void> tecla(Tecla t);
  Future<void> alternarMudo();
  Future<void> definirVolume(int v) async {}
  void mover(double dx, double dy) {}
  void rolar(double dy) {}
  void clicar() {}
  Future<void> digitar(String texto);
  Future<void> apagarLetra();
  Future<void> apagarLetras(int quantas) async {
    for (var i = 0; i < quantas; i++) {
      await apagarLetra();
    }
  }

  Future<void> confirmarTexto();
  Future<void> abrirApp(String id);
  Future<void> abrirEntrada(String id) async {}
  void soltar();

  @override
  void dispose() {
    _fechado = true;
    soltar();
    super.dispose();
  }
}
