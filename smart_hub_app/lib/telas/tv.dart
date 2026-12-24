import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controles/controle_tv.dart';
import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../pecas/icone_app.dart';
import '../pecas/objetos.dart';
import '../pecas/profundidade.dart';
import '../pecas/volume.dart';
import '../tema.dart';
import 'inicio.dart';

class TelaTv extends StatefulWidget {
  const TelaTv(this.aparelho, {super.key});
  final Aparelho aparelho;
  @override
  State<TelaTv> createState() => _TelaTvState();
}

class _TelaTvState extends State<TelaTv> {
  late final ControleTv _c = context.read<Casa>().tv(widget.aparelho);
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_c.conectar());
    _c.addListener(_verSePedeTexto);
    WidgetsBinding.instance.addPostFrameCallback((_) => _verSePedeTexto());
  }

  @override
  void dispose() {
    _c.removeListener(_verSePedeTexto);
    super.dispose();
  }

  bool _pedia = false;
  bool _tecladoAberto = false;

  /// Abre o teclado sozinho quando a TV abre um campo de texto, e fecha quando ela sai dele.
  void _verSePedeTexto() {
    if (!mounted || _pedia == _c.pedindoTexto) return;
    _pedia = _c.pedindoTexto;
    if (_pedia && !_tecladoAberto && (ModalRoute.of(context)?.isCurrent ?? false)) {
      unawaited(_abrirTeclado());
    } else if (!_pedia && _tecladoAberto) {
      Navigator.of(context).pop();
    }
  }

  void _tecla(Tecla t) => unawaited(mandar(context, () => _c.tecla(t)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final ligada = _c.energia == Energia.ligada;
      final abas = [('Setas', Icons.gamepad_rounded), if (_c.temPonteiro) ('Toque', Icons.touch_app_rounded), ('Apps', Icons.apps_rounded)];
      final aba = math.min(_aba, abas.length - 1);
      return Scaffold(
        resizeToAvoidBottomInset: false,
        body: Sala(
          luz: luzDaTv(_c),
          horizonte: .24,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, caixa) {
                final baixa = caixa.maxHeight < 680;
                return Column(
                  children: [
                    Row(
                      children: [
                        const BackButton(),
                        Expanded(
                          child: Text(widget.aparelho.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: letra(19, peso: 640)),
                        ),
                        IconButton(
                          tooltip: 'Teclado',
                          icon: const Icon(Icons.keyboard_rounded),
                          onPressed: ligada && _c.temTeclado ? _abrirTeclado : null,
                        ),
                        IconButton(
                          tooltip: 'Entradas',
                          icon: const Icon(Icons.input_rounded),
                          onPressed: ligada && _c.entradas.isNotEmpty ? () => _abrirEntradas(context) : null,
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                    if (!baixa)
                      Hero(
                        tag: widget.aparelho.id,
                        child: ObjetoAparelho(aparelho: widget.aparelho, controle: _c, largura: math.min(190, caixa.maxHeight * .23)),
                      ),
                    const SizedBox(height: 6),
                    Text(estadoDe(_c), style: letra(15, cor: Cores.apagado)),
                    const SizedBox(height: 12),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      child: ligada && _c.buscaEm != null ? _Busca(app: _c.buscaEm!, aoTocar: _abrirTeclado) : const SizedBox(width: double.infinity),
                    ),
                    Expanded(
                      child: ligada
                          ? AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              child: KeyedSubtree(
                                key: ValueKey(abas[aba].$1),
                                child: switch (abas[aba].$1) {
                                  'Setas' => Center(child: Direcional(aoTocar: _tecla)),
                                  'Toque' => _Toque(_c),
                                  _ => _Apps(_c),
                                },
                              ),
                            )
                          : _Apagada(_c),
                    ),
                    if (ligada) ...[
                      const SizedBox(height: 10),
                      _Abas(abas: abas, atual: aba, aoTrocar: (i) => setState(() => _aba = i)),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            BotaoEnergia(ligado: true, ocupado: false, aoTocar: () => mandar(context, _c.desligar)),
                            Botao3D(rotulo: 'Voltar', aoTocar: () => _tecla(Tecla.voltar), child: const Icon(Icons.arrow_back_rounded, size: 26)),
                            Botao3D(rotulo: 'Início', aoTocar: () => _tecla(Tecla.inicio), child: const Icon(Icons.home_rounded, size: 28)),
                            Botao3D(
                              rotulo: _c.mudo ? 'Tirar do mudo' : 'Mudo',
                              aoTocar: () => mandar(context, _c.alternarMudo),
                              child: Icon(_c.mudo ? Icons.volume_off_rounded : Icons.volume_mute_rounded, size: 26),
                            ),
                          ],
                        ),
                      ),
                      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 18), child: BarraVolume(_c)),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );

  Future<void> _abrirTeclado() async {
    _tecladoAberto = true;
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Cores.peca, builder: (_) => _Teclado(_c));
    _tecladoAberto = false;
  }

  void _abrirEntradas(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Cores.peca,
    builder: (folha) => Padding(
      padding: EdgeInsets.fromLTRB(12, 24, 12, 16 + folgaEmbaixo(folha)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Entradas', style: letra(22, peso: 660)),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final e in _c.entradas)
                  ListTile(
                    leading: const Icon(Icons.settings_input_hdmi_rounded),
                    title: Text(e.nome, style: letra(17)),
                    subtitle: e.conectada ? null : Text('Nada ligado nela', style: letra(14, cor: Cores.apagado)),
                    onTap: () {
                      Navigator.pop(folha);
                      unawaited(mandar(context, () => _c.abrirEntrada(e.id)));
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Apagada extends StatelessWidget {
  const _Apagada(this.c);
  final ControleTv c;
  @override
  Widget build(BuildContext context) {
    final ligando = c.energia == Energia.conectando || c.esperandoAceite;
    final conectar = c.faltaPermissao && !ligando;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Botao3D(
          rotulo: conectar ? 'Conectar a TV' : 'Ligar a TV',
          largura: 148,
          altura: 148,
          cor: ligando ? Cores.pecaAlta : Cores.luz,
          brilho: ligando ? null : Cores.luz,
          aoTocar: ligando ? null : () => mandar(context, conectar ? c.conectar : c.ligar),
          child: ligando
              ? const SizedBox.square(dimension: 48, child: CircularProgressIndicator(strokeWidth: 4, color: Cores.luz))
              : Icon(conectar ? Icons.link_rounded : Icons.power_settings_new_rounded, size: 60, color: const Color(0xFF2B1D05)),
        ),
        const SizedBox(height: 24),
        Text(
          c.esperandoAceite
              ? 'Olha pra TV e aceita o pedido'
              : ligando
              ? 'Acordando a TV'
              : conectar
              ? 'Conectar e aceitar na TV'
              : 'Ligar a TV',
          style: letra(20, peso: 640),
        ),
      ],
    );
  }
}

class _Abas extends StatelessWidget {
  const _Abas({required this.abas, required this.atual, required this.aoTrocar});
  final List<(String, IconData)> abas;
  final int atual;
  final ValueChanged<int> aoTrocar;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    height: 48,
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .32), borderRadius: BorderRadius.circular(20)),
    child: Stack(
      children: [
        AnimatedAlign(
          alignment: Alignment(abas.length == 1 ? 0 : -1 + 2 * atual / (abas.length - 1), 0),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: FractionallySizedBox(
            widthFactor: 1 / abas.length,
            child: Container(
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Cores.pecaAlta, borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        Positioned.fill(
          child: Row(
            children: [
              for (final (i, a) in abas.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == atual,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        aoTrocar(i);
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(child: Icon(a.$2, size: 19, color: i == atual ? Cores.texto : Cores.apagado)),
                          const SizedBox(width: 8),
                          Text(a.$1, style: letra(15, peso: 600, cor: i == atual ? Cores.texto : Cores.apagado)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Disco de setas que se inclina de verdade pro lado apertado.
class Direcional extends StatefulWidget {
  const Direcional({super.key, required this.aoTocar});
  final void Function(Tecla) aoTocar;
  @override
  State<Direcional> createState() => _DirecionalState();
}

class _DirecionalState extends State<Direcional> with SingleTickerProviderStateMixin {
  late final _forca = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 80),
    reverseDuration: const Duration(milliseconds: 420),
  );
  late final _curva = CurvedAnimation(parent: _forca, curve: Curves.easeOut, reverseCurve: Curves.elasticIn);
  Offset _lado = Offset.zero;
  Tecla _tecla = Tecla.ok;
  Timer? _segura;

  @override
  void dispose() {
    _segura?.cancel();
    _curva.dispose();
    _forca.dispose();
    super.dispose();
  }

  void _desceu(Offset p, double lado) {
    final d = p - Offset(lado / 2, lado / 2);
    if (d.distance < lado * .2) {
      _tecla = Tecla.ok;
      _lado = Offset.zero;
    } else if (d.dx.abs() > d.dy.abs()) {
      _tecla = d.dx > 0 ? Tecla.direita : Tecla.esquerda;
      _lado = Offset(d.dx.sign, 0);
    } else {
      _tecla = d.dy > 0 ? Tecla.baixo : Tecla.cima;
      _lado = Offset(0, d.dy.sign);
    }
    HapticFeedback.lightImpact();
    widget.aoTocar(_tecla);
    _forca.forward();
    if (_tecla != Tecla.ok) {
      _segura = Timer(const Duration(milliseconds: 400), () {
        _segura = Timer.periodic(const Duration(milliseconds: 130), (_) {
          HapticFeedback.selectionClick();
          widget.aoTocar(_tecla);
        });
      });
    }
    setState(() {});
  }

  void _subiu() {
    _segura?.cancel();
    _forca.forward().then((_) => mounted ? _forca.reverse() : null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caixa) {
      final lado = math.min(math.min(caixa.maxWidth - 40, caixa.maxHeight - 12), 330.0);
      final inclinacao = Inclinacao.de(context);
      Widget seta(Alignment a, IconData i, String rotulo, Tecla t) => Align(
        alignment: a,
        child: Semantics(
          button: true,
          label: rotulo,
          onTap: () => widget.aoTocar(t),
          child: SizedBox.square(
            dimension: lado * .26,
            child: Icon(i, size: lado * .13, color: Cores.apagado),
          ),
        ),
      );
      final disco = Stack(
        fit: StackFit.expand,
        children: [
          seta(Alignment.topCenter, Icons.keyboard_arrow_up_rounded, 'Cima', Tecla.cima),
          seta(Alignment.bottomCenter, Icons.keyboard_arrow_down_rounded, 'Baixo', Tecla.baixo),
          seta(Alignment.centerLeft, Icons.keyboard_arrow_left_rounded, 'Esquerda', Tecla.esquerda),
          seta(Alignment.centerRight, Icons.keyboard_arrow_right_rounded, 'Direita', Tecla.direita),
          Center(
            child: Semantics(
              button: true,
              label: 'OK',
              onTap: () => widget.aoTocar(Tecla.ok),
              child: AnimatedBuilder(
                animation: _curva,
                builder: (_, filho) {
                  final f = _tecla == Tecla.ok ? _curva.value.clamp(0.0, 1.0) : 0.0;
                  return Transform.scale(
                    scale: 1 - .06 * f,
                    child: Container(
                      width: lado * .38,
                      height: lado * .38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF474C53), Color(0xFF2B2E33)],
                        ),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5), offset: Offset(0, 9 - 7 * f), blurRadius: 18 - 12 * f)],
                      ),
                      child: filho,
                    ),
                  );
                },
                child: ExcludeSemantics(child: Text('OK', style: letra(lado * .075, peso: 680))),
              ),
            ),
          ),
        ],
      );
      return GestureDetector(
        onTapDown: (d) => _desceu(d.localPosition, lado),
        onTapUp: (_) => _subiu(),
        onTapCancel: _subiu,
        child: SizedBox.square(
          dimension: lado,
          child: AnimatedBuilder(
            animation: Listenable.merge([_curva, inclinacao]),
            builder: (_, _) {
              final f = _curva.value, i = inclinacao.value;
              return Bloco3D(
                largura: lado,
                altura: lado,
                espessura: 26,
                relevo: .5,
                raio: lado / 2,
                corLado: const Color(0xFF3B3F45),
                giroX: i.dy * .1 - _lado.dy * .2 * f,
                giroY: i.dx * .12 + _lado.dx * .2 * f,
                frente: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF34383D), Color(0xFF1D1F22)]),
                  ),
                  child: disco,
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class _Toque extends StatelessWidget {
  const _Toque(this.c);
  final ControleTv c;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            label: 'Área de toque da TV',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => c.mover(d.delta.dx * 2.2, d.delta.dy * 2.2),
              onTap: () {
                HapticFeedback.lightImpact();
                c.clicar();
              },
              child: Container(
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: .42), Colors.black.withValues(alpha: .2)],
                  ),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Text('Arrasta pra mover, toca pra clicar', style: letra(14, cor: Cores.apagado)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          label: 'Rolar a página',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => c.rolar(-d.delta.dy),
            child: Container(
              width: 56,
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .3), borderRadius: BorderRadius.circular(28)),
              child: const Icon(Icons.unfold_more_rounded, color: Cores.apagado),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Apps extends StatelessWidget {
  const _Apps(this.c);
  final ControleTv c;
  @override
  Widget build(BuildContext context) {
    if (c.apps.isEmpty) {
      return Center(
        child: Text('A TV ainda não mandou a lista de apps.', style: letra(16, cor: Cores.apagado)),
      );
    }
    return ShaderMask(
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, .04, .94, 1],
        colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
      ).createShader(r),
      blendMode: BlendMode.dstIn,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 96,
          mainAxisExtent: 74 + MediaQuery.textScalerOf(context).scale(34),
          crossAxisSpacing: 14,
          mainAxisSpacing: 12,
        ),
        itemCount: c.apps.length,
        itemBuilder: (context, i) {
          final app = c.apps[i];
          return Semantics(
            button: true,
            label: 'Abrir ${app.nome}',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.mediumImpact();
                unawaited(mandar(context, () => c.abrirApp(app.id)));
              },
              child: Column(
                children: [
                  AnimatedScale(
                    scale: app.id == c.appAtual ? 1.08 : 1,
                    duration: const Duration(milliseconds: 260),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(17),
                        boxShadow: const [BoxShadow(color: Color(0x80000000), offset: Offset(0, 6), blurRadius: 12)],
                      ),
                      child: IconeApp(app, tamanho: 64),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Text(
                      app.nome,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: letra(13, altura: 1.15, cor: app.id == c.appAtual ? Cores.luz : Cores.texto),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Busca extends StatelessWidget {
  const _Busca({required this.app, required this.aoTocar});
  final String app;
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
    child: Material(
      color: Cores.peca,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, size: 22, color: Cores.luz),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Buscar no $app', style: letra(16, cor: Cores.apagado)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Teclado extends StatefulWidget {
  const _Teclado(this.c);
  final ControleTv c;
  @override
  State<_Teclado> createState() => _TecladoState();
}

class _TecladoState extends State<_Teclado> {
  final _texto = TextEditingController();
  late final String? _busca = widget.c.pedindoTexto ? null : widget.c.buscaEm;
  late final bool _aoVivo = _busca == null && widget.c.escreveAoVivo && widget.c.pedindoTexto;
  late final bool _senha = _aoVivo && widget.c.pedindoSenha;
  String _naTv = '';
  bool _mandando = false;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  /// Leva pra TV só o que mudou. Uma remessa por vez, senão as letras chegam trocadas.
  Future<void> _acompanhar() async {
    if (_mandando) return;
    _mandando = true;
    try {
      while (mounted && _texto.text != _naTv) {
        final novo = _texto.text;
        final (apagar, por) = mudancaDeTexto(_naTv, novo);
        if (apagar > 0) await widget.c.apagarLetras(apagar);
        if (por.isNotEmpty) await widget.c.digitar(por);
        _naTv = novo;
      }
    } finally {
      _mandando = false;
    }
  }

  Future<void> _enviar() async {
    final t = _texto.text.trim();
    if (_aoVivo) {
      await mandar(context, () async {
        await _acompanhar();
        await widget.c.confirmarTexto();
      });
    } else if (t.isNotEmpty) {
      await mandar(context, () async {
        if (_busca != null) {
          await widget.c.buscar(t);
          if (mounted) Navigator.of(context).pop();
        } else {
          await widget.c.digitar(_texto.text);
          _texto.clear();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 24, 20, 20 + folgaEmbaixo(context)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_busca != null ? 'Buscar no $_busca' : 'Escrever na TV', style: letra(22, peso: 660)),
        if (_busca == null) ...[
          const SizedBox(height: 4),
          Text(_aoVivo ? 'O que você digita vai aparecendo na TV.' : 'Primeiro abre um campo de busca na TV.', style: letra(15, cor: Cores.apagado)),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _texto,
          autofocus: true,
          obscureText: _senha,
          enableSuggestions: !_senha,
          autocorrect: !_senha,
          style: letra(18),
          textInputAction: _busca != null ? TextInputAction.search : TextInputAction.send,
          onChanged: _aoVivo ? (_) => mandar(context, _acompanhar) : null,
          onSubmitted: (_) => _enviar(),
          decoration: InputDecoration(
            filled: true,
            fillColor: Cores.chao,
            hintText: _busca != null ? 'O que você quer ver?' : 'O que você quer escrever?',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (_busca == null && !_aoVivo) ...[
              Botao3D(
                rotulo: 'Apagar uma letra',
                altura: 56,
                raio: 18,
                aoTocar: () => mandar(context, widget.c.apagarLetra),
                child: const Icon(Icons.backspace_outlined, size: 22),
              ),
              const SizedBox(width: 12),
              Botao3D(
                rotulo: 'Confirmar na TV',
                altura: 56,
                raio: 18,
                aoTocar: () => mandar(context, widget.c.confirmarTexto),
                child: const Icon(Icons.keyboard_return_rounded, size: 24),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Botao3D(
                rotulo: _busca != null ? 'Buscar na TV' : (_aoVivo ? 'Confirmar na TV' : 'Enviar pra TV'),
                altura: 56,
                largura: double.infinity,
                raio: 18,
                cor: Cores.luz,
                aoTocar: _enviar,
                child: Text(
                  _busca != null ? 'Buscar' : (_aoVivo ? 'Confirmar' : 'Enviar'),
                  style: letra(17, peso: 700, cor: const Color(0xFF2B1D05)),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Quantas letras apagar do fim e o que escrever depois, pra `antes` virar `depois`.
@visibleForTesting
(int, String) mudancaDeTexto(String antes, String depois) {
  final a = antes.characters.toList(), d = depois.characters.toList();
  var iguais = 0;
  while (iguais < a.length && iguais < d.length && a[iguais] == d[iguais]) {
    iguais++;
  }
  return (a.length - iguais, d.skip(iguais).join());
}
