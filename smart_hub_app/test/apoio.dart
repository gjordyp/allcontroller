import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_hub_app/controles/ar.dart';
import 'package:smart_hub_app/controles/ar_tuya.dart';
import 'package:smart_hub_app/controles/controle_tv.dart';
import 'package:smart_hub_app/estado/casa.dart';
import 'package:smart_hub_app/modelos/aparelho.dart';
import 'package:smart_hub_app/pecas/profundidade.dart';
import 'package:smart_hub_app/telas/inicio.dart';
import 'package:smart_hub_app/tema.dart';

class TvFalsa extends ControleTv {
  TvFalsa({bool ligada = true}) {
    energia = ligada ? Energia.ligada : Energia.desligada;
    volume = 34;
    appAtual = 'youtube';
    apps = const [
      AppTv('youtube', 'YouTube', cor: 0xFFE02020),
      AppTv('netflix', 'Netflix', cor: 0xFF101010),
      AppTv('prime', 'Prime Video', cor: 0xFF1A98FF),
      AppTv('disney', 'Disney+', cor: 0xFF10317A),
      AppTv('globo', 'Globoplay', cor: 0xFFF05A28),
      AppTv('nav', 'Navegador da Web da televisão', cor: 0xFF3C5A99),
    ];
    entradas = const [EntradaTv('h1', 'HDMI 1'), EntradaTv('h2', 'HDMI 2', conectada: false)];
  }
  final feito = <String>[];
  @override
  bool get escreveAoVivo => true;
  @override
  String? buscaEm;
  @override
  Future<void> buscar(String texto) async => feito.add('busca $texto');
  @override
  bool get volumeExato => true;
  @override
  bool get temPonteiro => true;
  @override
  Future<void> conectar() async {}
  @override
  Future<void> ligar() async => feito.add('ligar');
  @override
  Future<void> desligar() async => feito.add('desligar');
  @override
  Future<void> tecla(Tecla t) async => feito.add(t.name);
  @override
  Future<void> alternarMudo() async => feito.add('mudo');
  @override
  Future<void> definirVolume(int v) async {
    volume = v;
    feito.add('volume $v');
    avisar();
  }

  @override
  Future<void> digitar(String texto) async => feito.add(texto);
  @override
  Future<void> apagarLetra() async => feito.add('apaga');
  @override
  Future<void> confirmarTexto() async => feito.add('confirma');
  @override
  Future<void> abrirApp(String id) async => feito.add('app $id');
  @override
  void soltar() {}
}

class CasaFalsa extends Casa {
  CasaFalsa(super.prefs, this.controles, List<Aparelho> lista) {
    aparelhos = lista;
    pronta = true;
  }
  final Map<String, ChangeNotifier> controles;
  @override
  List<Aparelho> get aVista => aparelhos;
  @override
  ControleTv tv(Aparelho a) => controles[a.id]! as ControleTv;
  @override
  ControleAr ar(Aparelho a) => controles[a.id]! as ControleAr;
  @override
  Listenable controle(Aparelho a) => controles[a.id]!;
  @override
  void acordou() {}
}

const tvSala = Aparelho(id: 'sala', nome: 'TV da sala', marca: Marca.lg, ip: '192.0.2.17');
const tvQuarto = Aparelho(id: 'quarto', nome: 'TV do quarto', marca: Marca.lg, ip: '192.0.2.13');
const arQuarto = Aparelho(id: 'ar', nome: 'Ar do quarto', marca: Marca.tuya, ip: '192.0.2.2');

ControleAr arLigado() => ArTuya(ip: '192.0.2.2', id: 'ar', chave: '0123456789abcdef')
  ..conectado = true
  ..ligado = true
  ..alvo = 22
  ..ambiente = 26;

Future<void> prepararFontes() async {
  agora = () => DateTime(2026, 12, 24, 15);
  final canais = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  for (final nome in ['method', 'accelerometer']) {
    canais.setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/sensors/$nome'), (_) async => null);
  }
  final f = FontLoader('Archivo')..addFont(Future.value(ByteData.sublistView(File('assets/fontes/Archivo-Variavel.ttf').readAsBytesSync())));
  await f.load();
  final raiz = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final icones = File('$raiz/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icones.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icones.readAsBytesSync())))).load();
  }
}

Future<CasaFalsa> montar(
  WidgetTester t,
  Widget tela, {
  Map<String, ChangeNotifier>? controles,
  List<Aparelho>? lista,
  Size tamanho = const Size(384, 832),
  double texto = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = tamanho * 2;
  t.view.padding = const FakeViewPadding(top: 60, bottom: 48);
  addTearDown(t.view.reset);
  final casa = CasaFalsa(
    await SharedPreferences.getInstance(),
    controles ?? {'sala': TvFalsa(), 'quarto': TvFalsa(ligada: false), 'ar': arLigado()},
    lista ?? const [tvSala, tvQuarto, arQuarto],
  );
  await t.pumpWidget(
    ChangeNotifierProvider<Casa>.value(
      value: casa,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: temaDoApp(),
        builder: (c, f) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(texto)),
          child: Inclinacao(child: f!),
        ),
        home: tela,
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 900));
  return casa;
}

class ArComTimer extends ArTuya {
  ArComTimer() : super(ip: '192.0.2.2', id: 'ar', chave: '0123456789abcdef') {
    conectado = true;
    ligado = true;
  }
  final pedidos = <int?>[];

  @override
  Future<void> conectar() async {}

  @override
  bool get temTimer => true;

  @override
  Future<void> armarTimer(int? minutos) async {
    pedidos.add(minutos);
    timer = minutos == null ? null : TimerDoAr(DateTime(2026, 12, 24, 23, 40), liga: false);
    notifyListeners();
  }
}

/// Espera a folha de baixo subir ou descer: o ar 3D nunca para, então `pumpAndSettle` não serve.
Future<void> assentar(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
