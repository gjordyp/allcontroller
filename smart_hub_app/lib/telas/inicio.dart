import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controles/ar.dart';
import '../controles/controle_tv.dart';
import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../pecas/objetos.dart';
import '../pecas/profundidade.dart';
import '../pecas/volume.dart';
import '../tema.dart';
import 'ajustes.dart';
import 'ar.dart';
import 'cenas.dart';
import 'procurar.dart';
import 'tv.dart';

Route<T> subir<T>(Widget tela) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 460),
  reverseTransitionDuration: const Duration(milliseconds: 320),
  pageBuilder: (_, _, _) => tela,
  transitionsBuilder: (_, a, _, filho) => FadeTransition(
    opacity: CurvedAnimation(
      parent: a,
      curve: const Interval(0, .6, curve: Curves.easeOut),
    ),
    child: filho,
  ),
);

class TelaInicio extends StatefulWidget {
  const TelaInicio({super.key});
  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> with WidgetsBindingObserver {
  final _paginas = PageController(viewportFraction: .7);
  int _atual = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState e) {
    if (e == AppLifecycleState.resumed) context.read<Casa>().acordou();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _paginas.dispose();
    super.dispose();
  }

  void _abrir(Aparelho a) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).push(subir<void>(a.ehAr ? TelaAr(a) : TelaTv(a)));
  }

  static String get _saudacao => switch (agora().hour) {
    < 5 => 'Boa madrugada',
    < 12 => 'Bom dia',
    < 18 => 'Boa tarde',
    _ => 'Boa noite',
  };

  @override
  Widget build(BuildContext context) {
    final casa = context.watch<Casa>();
    final lista = casa.aVista;
    if (_atual >= lista.length) _atual = math.max(0, lista.length - 1);
    final foco = lista.isEmpty ? null : lista[_atual];
    return Scaffold(
      body: ListenableBuilder(
        listenable: foco == null ? casa : casa.controle(foco),
        builder: (context, conteudo) =>
            Sala(luz: foco == null ? null : (foco.ehAr ? luzDoAr(casa.ar(foco)) : luzDaTv(casa.tv(foco))), horizonte: .54, child: conteudo!),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
                child: Row(
                  children: [
                    Expanded(child: Text(_saudacao, style: letra(30, peso: 640, largura: 108))),
                    IconButton(
                      tooltip: 'Procurar aparelhos',
                      icon: const Icon(Icons.add_rounded, size: 28),
                      onPressed: () => Navigator.of(context).push(subir<void>(const TelaProcurar())),
                    ),
                    IconButton(
                      tooltip: 'Ajustes',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => Navigator.of(context).push(subir<void>(const TelaAjustes())),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: casa.pronta && casa.novos.isNotEmpty ? _Achado(casa.novos.first) : const SizedBox(width: double.infinity),
              ),
              if (!casa.pronta)
                const Spacer()
              else if (foco == null)
                const Expanded(child: _Vazia())
              else ...[
                const Align(alignment: Alignment.centerLeft, child: FaixaCenas()),
                Expanded(
                  child: PageView.builder(
                    controller: _paginas,
                    clipBehavior: Clip.none,
                    itemCount: lista.length,
                    onPageChanged: (i) {
                      HapticFeedback.selectionClick();
                      setState(() => _atual = i);
                    },
                    itemBuilder: (context, i) => _NoPalco(
                      paginas: _paginas,
                      indice: i,
                      aparelho: lista[i],
                      controle: casa.controle(lista[i]),
                      aoAbrir: () => i == _atual
                          ? _abrir(lista[i])
                          : _paginas.animateToPage(i, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic),
                    ),
                  ),
                ),
                _Pontos(total: lista.length, atual: _atual),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: const Interval(.4, 1, curve: Curves.easeOut),
                  switchOutCurve: const Interval(.6, 1, curve: Curves.easeIn),
                  transitionBuilder: (w, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                      child: w,
                    ),
                  ),
                  child: _Painel(key: ValueKey(foco.id), aparelho: foco, controle: casa.controle(foco), aoAbrir: () => _abrir(foco)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Achado extends StatelessWidget {
  const _Achado(this.aparelho);
  final Aparelho aparelho;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
    decoration: BoxDecoration(color: Cores.peca, borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        Icon(aparelho.ehAr ? Icons.ac_unit_rounded : Icons.tv_rounded, size: 22, color: aparelho.ehAr ? Cores.frio : Cores.luz),
        const SizedBox(width: 12),
        Expanded(
          child: Text('Achei ${aparelho.nome}', maxLines: 2, overflow: TextOverflow.ellipsis, style: letra(15)),
        ),
        TextButton(onPressed: () => unawaited(adicionarAparelho(context, aparelho)), child: const Text('Adicionar')),
        IconButton(tooltip: 'Agora não', icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => context.read<Casa>().ignorar(aparelho)),
      ],
    ),
  );
}

/// Coloca cada aparelho no palco: o do meio de frente, os outros virados e recuados.
class _NoPalco extends StatelessWidget {
  const _NoPalco({required this.paginas, required this.indice, required this.aparelho, required this.controle, required this.aoAbrir});
  final PageController paginas;
  final int indice;
  final Aparelho aparelho;
  final Listenable controle;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caixa) {
      final largura = math.min(caixa.maxWidth * 1.14, caixa.maxHeight * 1.25);
      return AnimatedBuilder(
        animation: paginas,
        builder: (context, _) {
          final pagina = paginas.hasClients && paginas.position.haveDimensions ? paginas.page! : paginas.initialPage.toDouble();
          final d = (indice - pagina).clamp(-1.5, 1.5);
          final longe = d.abs().clamp(0.0, 1.0);
          return Opacity(
            opacity: 1 - .55 * longe,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0011)
                ..translateByDouble(-d * 6, 0, longe * 190, 1),
              child: Semantics(
                button: true,
                label: 'Abrir controle de ${aparelho.nome}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: aoAbrir,
                  child: OverflowBox(
                    minWidth: 0,
                    maxWidth: math.max(largura, caixa.maxWidth),
                    child: Center(
                      child: Hero(
                        tag: aparelho.id,
                        flightShuttleBuilder: (_, _, _, de, _) => FittedBox(child: (de.widget as Hero).child),
                        child: ObjetoAparelho(aparelho: aparelho, controle: controle, largura: largura, giro: d * .62, vivo: longe < .5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _Pontos extends StatelessWidget {
  const _Pontos({required this.total, required this.atual});
  final int total, atual;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (total > 1)
          for (var i = 0; i < total; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == atual ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == atual ? Cores.texto : Cores.apagado.withValues(alpha: .4),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
      ],
    ),
  );
}

/// Trocado nos testes, pra saudação não depender da hora em que rodam.
@visibleForTesting
DateTime Function() agora = DateTime.now;

String estadoDe(Object c) {
  if (c is ControleTv) {
    if (c.esperandoAceite) return 'Aceita o pedido na tela da TV';
    return switch (c.energia) {
      Energia.ligada => c.aberto?.nome ?? 'Ligada',
      Energia.conectando => 'Ligando...',
      Energia.desligada => c.faltaPermissao ? 'Está ligada, falta conectar' : 'Não respondeu: desligada ou fora do Wi-Fi',
    };
  }
  final ar = c as ControleAr;
  if (!ar.temChave) return ar.naRede ? 'Está na rede, falta conectar' : 'Falta conectar';
  if (!ar.conectado) return ar.erro == null ? 'Conectando...' : 'Sem resposta do ar. Confere se ele está na internet.';
  if (ar.erro case final falha?) return falha;
  if (!ar.ligado) return 'Desligado';
  return '${ar.modo.nome}${ar.ambiente == null ? '' : ', quarto a ${ar.ambiente}°'}';
}

class _Painel extends StatelessWidget {
  const _Painel({super.key, required this.aparelho, required this.controle, required this.aoAbrir});
  final Aparelho aparelho;
  final Listenable controle;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controle,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        children: [
          Text(aparelho.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: letra(26, peso: 660, largura: 106)),
          const SizedBox(height: 4),
          Text(
            estadoDe(controle),
            maxLines: 2,
            textAlign: TextAlign.center,
            style: letra(16, cor: Cores.apagado),
          ),
          const SizedBox(height: 22),
          if (controle case final ControleTv tv) _RapidoTv(tv, aoAbrir: aoAbrir) else _RapidoAr(controle as ControleAr, aoAbrir: aoAbrir),
        ],
      ),
    ),
  );
}

class BotaoEnergia extends StatelessWidget {
  const BotaoEnergia({super.key, required this.ligado, required this.ocupado, required this.aoTocar, this.cor = Cores.luz});
  final bool ligado, ocupado;
  final VoidCallback? aoTocar;
  final Color cor;
  @override
  Widget build(BuildContext context) => Botao3D(
    rotulo: ligado ? 'Desligar' : 'Ligar',
    cor: ligado ? cor : Cores.pecaAlta,
    brilho: ligado ? cor : null,
    aoTocar: ocupado ? null : aoTocar,
    child: ocupado
        ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3, color: Cores.luz))
        : Icon(Icons.power_settings_new_rounded, size: 28, color: ligado ? const Color(0xFF2B1D05) : Cores.texto),
  );
}

class _RapidoTv extends StatelessWidget {
  const _RapidoTv(this.c, {required this.aoAbrir});
  final ControleTv c;
  final VoidCallback aoAbrir;
  @override
  Widget build(BuildContext context) {
    final ligada = c.energia == Energia.ligada;
    if (c.faltaPermissao && !ligada) {
      return Botao3D(
        rotulo: 'Conectar a TV',
        largura: double.infinity,
        raio: 24,
        cor: Cores.luz,
        aoTocar: aoAbrir,
        child: Text('Conectar', style: letra(18, peso: 700, cor: const Color(0xFF2B1D05))),
      );
    }
    return Row(
      children: [
        BotaoEnergia(ligado: ligada, ocupado: c.energia == Energia.conectando, aoTocar: () => mandar(context, ligada ? c.desligar : c.ligar)),
        const SizedBox(width: 12),
        Expanded(child: BarraVolume(c)),
        const SizedBox(width: 12),
        Botao3D(
          rotulo: c.mudo ? 'Tirar do mudo' : 'Mudo',
          aoTocar: ligada ? () => mandar(context, c.alternarMudo) : null,
          child: Icon(c.mudo ? Icons.volume_off_rounded : Icons.volume_mute_rounded, size: 26),
        ),
      ],
    );
  }
}

class _RapidoAr extends StatelessWidget {
  const _RapidoAr(this.c, {required this.aoAbrir});
  final ControleAr c;
  final VoidCallback aoAbrir;
  @override
  Widget build(BuildContext context) {
    if (!c.temChave) {
      return Botao3D(
        rotulo: 'Conectar o ar',
        largura: double.infinity,
        raio: 24,
        cor: Cores.frio,
        aoTocar: aoAbrir,
        child: Text('Conectar o ar', style: letra(18, peso: 680, cor: const Color(0xFF08222E))),
      );
    }
    final pode = c.conectado && c.ligado;
    return Row(
      children: [
        BotaoEnergia(ligado: c.ligado, ocupado: false, cor: corDoModo(c.modo), aoTocar: c.conectado ? c.alternar : null),
        const Spacer(),
        Botao3D(
          rotulo: 'Menos um grau',
          repetir: true,
          aoTocar: pode ? () => c.definirAlvo(c.alvo - 1) : null,
          child: const Icon(Icons.remove_rounded, size: 28),
        ),
        SizedBox(
          width: 104,
          child: Text(
            '${c.alvo}°',
            textAlign: TextAlign.center,
            style: letra(44, peso: 600, cor: pode ? Cores.texto : Cores.apagado),
          ),
        ),
        Botao3D(
          rotulo: 'Mais um grau',
          repetir: true,
          aoTocar: pode ? () => c.definirAlvo(c.alvo + 1) : null,
          child: const Icon(Icons.add_rounded, size: 28),
        ),
      ],
    );
  }
}

class _Vazia extends StatelessWidget {
  const _Vazia();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('Sua casa ainda está vazia', textAlign: TextAlign.center, style: letra(30, peso: 660, largura: 106)),
        const SizedBox(height: 10),
        Text(
          'Deixa as TVs e o ar ligados no mesmo Wi-Fi do celular que eu acho todos eles.',
          textAlign: TextAlign.center,
          style: letra(17, cor: Cores.apagado, altura: 1.35),
        ),
        const SizedBox(height: 28),
        Botao3D(
          rotulo: 'Procurar aparelhos',
          largura: double.infinity,
          raio: 24,
          cor: Cores.luz,
          brilho: Cores.luz,
          aoTocar: () => unawaited(Navigator.of(context).push(subir<void>(const TelaProcurar()))),
          child: Text('Procurar aparelhos', style: letra(18, peso: 700, cor: const Color(0xFF2B1D05))),
        ),
      ],
    ),
  );
}
