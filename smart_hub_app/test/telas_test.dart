import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_hub_app/controles/ar_tuya.dart';
import 'package:smart_hub_app/pecas/volume.dart';
import 'package:smart_hub_app/telas/ajustes.dart';
import 'package:smart_hub_app/telas/ar.dart';
import 'package:smart_hub_app/telas/cenas.dart';
import 'package:smart_hub_app/telas/inicio.dart';
import 'package:smart_hub_app/telas/tv.dart';

import 'apoio.dart';

void main() {
  setUpAll(prepararFontes);

  Future<void> foto(WidgetTester t, String nome) => expectLater(find.byType(MaterialApp), matchesGoldenFile('fotos/$nome.png'));

  testWidgets('início: TV ligada, desligada e ar', (t) async {
    await montar(t, const TelaInicio());
    await foto(t, 'inicio_tv');
    await t.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await t.pump(const Duration(milliseconds: 90));
    await foto(t, 'inicio_passando');
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 700));
    await foto(t, 'inicio_desligada');
    await t.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await foto(t, 'inicio_ar');
  });

  testWidgets('sem aparelho mostra como começar', (t) async {
    await montar(t, const TelaInicio(), controles: {}, lista: const []);
    expect(find.text('Procurar aparelhos'), findsOneWidget);
    await foto(t, 'inicio_vazio');
  });

  testWidgets('controle da TV manda as teclas certas', (t) async {
    final tv = TvFalsa();
    await montar(t, const TelaTv(tvSala), controles: {'sala': tv}, lista: const [tvSala]);
    await foto(t, 'tv_setas');
    final disco = t.getRect(find.byType(Direcional));
    await t.tapAt(disco.center - Offset(0, disco.shortestSide * .36));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await foto(t, 'tv_apertando');
    await t.pump(const Duration(seconds: 1));
    await t.tapAt(disco.center);
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.bySemanticsLabel('Voltar').last);
    await t.pump(const Duration(seconds: 1));
    expect(tv.feito, ['cima', 'ok', 'voltar']);
    await t.tap(find.text('Apps'));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    await foto(t, 'tv_apps');
    await t.tap(find.text('Netflix'));
    expect(tv.feito.last, 'app netflix');
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('arrastar o volume manda o valor final', (t) async {
    final tv = TvFalsa();
    await montar(t, const TelaTv(tvSala), controles: {'sala': tv}, lista: const [tvSala]);
    final barra = t.getRect(find.byType(BarraVolume));
    await t.timedDragFrom(barra.centerLeft + const Offset(20, 0), Offset(barra.width / 2 - 20, 0), const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 300));
    expect(tv.volume, closeTo(50, 2));
  });

  testWidgets('TV desligada oferece ligar', (t) async {
    final tv = TvFalsa(ligada: false);
    await montar(t, const TelaTv(tvSala), controles: {'sala': tv}, lista: const [tvSala]);
    await foto(t, 'tv_desligada');
    await t.tap(find.bySemanticsLabel('Ligar a TV').first);
    await t.pump(const Duration(seconds: 1));
    expect(tv.feito, ['ligar']);
  });

  testWidgets('cena Dormir desliga a TV e põe o ar em 23', (t) async {
    final tv = TvFalsa();
    final ar = arLigado();
    final casa = await montar(t, const TelaInicio(), controles: {'sala': tv, 'ar': ar}, lista: const [tvSala, arQuarto]);
    await casa.guardarCena(cenasProntas(casa.aparelhos).first);
    await t.pump();
    await foto(t, 'inicio_cenas');
    await t.tap(find.text('Dormir'));
    await t.pump(const Duration(seconds: 1));
    expect(tv.feito, ['desligar']);
    expect(ar.alvo, 23);
    await t.pump(const Duration(seconds: 5));
    await montar(t, TelaCena(casa.cenas.first));
    await foto(t, 'cena');
  });

  testWidgets('ar ligado e ar sem chave', (t) async {
    await montar(t, const TelaAr(arQuarto));
    await foto(t, 'ar');
    await montar(
      t,
      const TelaAr(arQuarto),
      controles: {'ar': ArTuya(ip: '192.0.2.2', id: 'ar')},
      lista: const [arQuarto],
    );
    await foto(t, 'ar_sem_chave');
  });

  testWidgets('timer do ar: escolhe, mostra a hora e cancela', (t) async {
    final ar = ArComTimer();
    await montar(t, const TelaAr(arQuarto), controles: {'ar': ar}, lista: const [arQuarto]);
    await t.ensureVisible(find.text('Timer pra desligar'));
    await t.tap(find.text('Timer pra desligar'));
    await assentar(t);
    await foto(t, 'ar_timer');
    await t.tap(find.text('2 h'));
    await assentar(t);
    expect(ar.pedidos, [120]);
    expect(find.text('Desliga às 23:40'), findsOneWidget);
    await foto(t, 'ar_timer_armado');
    await t.tap(find.text('Desliga às 23:40'));
    await assentar(t);
    await t.tap(find.text('Cancelar o timer das 23:40'));
    await assentar(t);
    expect(ar.pedidos, [120, null]);
    expect(find.text('Timer pra desligar'), findsOneWidget);
  });

  for (final (nome, tamanho, texto) in const [
    ('pequena', Size(320, 568), 1.3),
    ('letra grande', Size(384, 832), 1.8),
    ('larga', Size(700, 900), 1.0),
  ]) {
    testWidgets('nada estoura em tela $nome', (t) async {
      for (final tela in <Widget>[
        const TelaInicio(),
        const TelaTv(tvSala),
        const TelaTv(tvQuarto),
        const TelaAr(arQuarto),
        const TelaAjustes(),
        TelaCena(cenasProntas(const [tvSala, tvQuarto, arQuarto]).first),
      ]) {
        await montar(
          t,
          KeyedSubtree(key: UniqueKey(), child: tela),
          tamanho: tamanho,
          texto: texto,
        );
        expect(t.takeException(), isNull, reason: '${tela.runtimeType}');
      }
    });
  }

  testWidgets('teclado abre sozinho quando a TV pede texto e escreve ao vivo', (t) async {
    final tv = TvFalsa();
    await montar(t, const TelaTv(tvSala), controles: {'sala': tv}, lista: const [tvSala]);
    expect(find.byType(TextField), findsNothing);
    tv.pedindoTexto = true;
    tv.avisar();
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'gol');
    await t.pump();
    await t.enterText(find.byType(TextField), 'gato');
    await t.pump();
    expect(tv.feito, ['gol', 'apaga', 'apaga', 'ato']);
    await foto(t, 'teclado');
    await t.tap(find.text('Confirmar'));
    await t.pump(const Duration(milliseconds: 100));
    expect(tv.feito.last, 'confirma');
    tv.pedindoTexto = false;
    tv.avisar();
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TelaTv), findsOneWidget);
  });

  testWidgets('com o YouTube aberto a busca vai inteira pra TV', (t) async {
    final tv = TvFalsa()..buscaEm = 'YouTube';
    await montar(t, const TelaTv(tvSala), controles: {'sala': tv}, lista: const [tvSala]);
    await foto(t, 'tv_youtube');
    await t.tap(find.text('Buscar no YouTube'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await t.enterText(find.byType(TextField), 'música de natal');
    await t.tap(find.text('Buscar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(tv.feito, ['busca música de natal']);
    expect(find.byType(TextField), findsNothing);
  });
}
