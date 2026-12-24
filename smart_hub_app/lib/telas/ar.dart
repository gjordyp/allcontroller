import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controles/ar.dart';
import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../pecas/objetos.dart';
import '../pecas/profundidade.dart';
import '../servicos/google_home.dart';
import '../tema.dart';
import 'inicio.dart';

class TelaAr extends StatelessWidget {
  const TelaAr(this.aparelho, {super.key});
  final Aparelho aparelho;

  @override
  Widget build(BuildContext context) {
    final c = context.select<Casa, ControleAr>((k) => k.ar(aparelho));
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
        body: Sala(
          luz: luzDoAr(c),
          horizonte: .3,
          child: SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    const BackButton(),
                    Expanded(
                      child: Text(aparelho.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: letra(19, peso: 640)),
                    ),
                  ],
                ),
                Expanded(child: c.temChave ? _Controle(aparelho, c) : _Conectar(aparelho)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Controle extends StatelessWidget {
  const _Controle(this.aparelho, this.c);
  final Aparelho aparelho;
  final ControleAr c;

  @override
  Widget build(BuildContext context) {
    final pode = c.conectado && c.ligado;
    return LayoutBuilder(
      builder: (context, caixa) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: caixa.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    Hero(
                      tag: aparelho.id,
                      child: ObjetoAparelho(aparelho: aparelho, controle: c, largura: math.min(230, caixa.maxHeight * .3)),
                    ),
                    Text(
                      estadoDe(c),
                      textAlign: TextAlign.center,
                      style: letra(15, cor: Cores.apagado),
                    ),
                  ],
                ),
                BotaoTemperatura(c, lado: math.min(caixa.maxWidth - 56, caixa.maxHeight * (c.temTimer ? .36 : .42)).clamp(200, 320)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Titulo('Modo'),
                    Row(
                      children: [
                        for (final m in c.modos) ...[
                          if (m != c.modos.first) const SizedBox(width: 8),
                          Expanded(
                            child: _Opcao(
                              nome: m.nome,
                              icone: _icones[m]!,
                              ligada: c.modo == m,
                              cor: corDoModo(m),
                              aoTocar: pode ? () => c.definirModo(m) : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (c.temVento) const _Titulo('Velocidade do vento'),
                    if (c.temVento || c.temBalanco)
                      Row(
                        children: [
                          if (c.temVento)
                            for (final (codigo, nome, icone) in const [
                              ('low', 'Fraco', Icons.wind_power_outlined),
                              ('middle', 'Médio', Icons.air_rounded),
                              ('high', 'Forte', Icons.cyclone_rounded),
                              ('auto', 'Auto', Icons.auto_mode_rounded),
                            ]) ...[
                              if (codigo != 'low') const SizedBox(width: 8),
                              Expanded(
                                child: _Opcao(
                                  nome: nome,
                                  icone: icone,
                                  ligada: c.vento == codigo,
                                  cor: corDoModo(c.modo),
                                  aoTocar: pode ? () => c.definirVento(codigo) : null,
                                ),
                              ),
                            ],
                          if (c.temBalanco) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: _Opcao(
                                nome: 'Aleta',
                                icone: Icons.swap_vert_rounded,
                                ligada: c.balanco,
                                cor: corDoModo(c.modo),
                                aoTocar: pode ? c.alternarBalanco : null,
                              ),
                            ),
                          ],
                        ],
                      ),
                    if (c.temTimer) ...[
                      const SizedBox(height: 14),
                      Botao3D(
                        rotulo: 'Timer',
                        largura: double.infinity,
                        altura: 52,
                        raio: 18,
                        cor: c.timer == null ? Cores.peca : corDoModo(c.modo),
                        aoTocar: c.conectado && !c.armandoTimer ? () => unawaited(_abrirTimer(context, c)) : null,
                        child: _TextoTimer(c),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _icones = {
    ModoAr.frio: Icons.ac_unit_rounded,
    ModoAr.quente: Icons.wb_sunny_rounded,
    ModoAr.auto: Icons.hdr_auto_rounded,
    ModoAr.seco: Icons.water_drop_outlined,
    ModoAr.vento: Icons.air_rounded,
  };
}

String _horaDe(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class _TextoTimer extends StatelessWidget {
  const _TextoTimer(this.c);
  final ControleAr c;
  @override
  Widget build(BuildContext context) {
    final t = c.timer;
    final tinta = t == null ? Cores.texto : const Color(0xFF12181C);
    final texto = c.armandoTimer
        ? 'Falando com o Google...'
        : t == null
        ? (c.ligado ? 'Timer pra desligar' : 'Timer pra ligar')
        : '${t.liga ? 'Liga' : 'Desliga'} às ${_horaDe(t.fim)}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined, size: 21, color: tinta),
            const SizedBox(width: 8),
            Text(texto, style: letra(16, peso: 600, cor: tinta)),
          ],
        ),
      ),
    );
  }
}

Future<void> _abrirTimer(BuildContext context, ControleAr c) async {
  final minutos = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Cores.peca,
    builder: (folha) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 16 + folgaEmbaixo(folha)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.ligado ? 'Desligar o ar daqui a' : 'Ligar o ar daqui a', style: letra(22, peso: 660)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final m in const [30, 60, 120, 180, 240, 360, 480, 720])
                ActionChip(
                  label: Text(m < 60 ? '$m min' : '${m ~/ 60} h', style: letra(17, peso: 600)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  onPressed: () => Navigator.pop(folha, m),
                ),
            ],
          ),
          if (c.timer case final t?) ...[
            const SizedBox(height: 16),
            TextButton(onPressed: () => Navigator.pop(folha, 0), child: Text('Cancelar o timer das ${_horaDe(t.fim)}')),
          ],
        ],
      ),
    ),
  );
  if (minutos != null) await c.armarTimer(minutos == 0 ? null : minutos);
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(texto, style: letra(14, peso: 600, cor: Cores.apagado)),
  );
}

class _Opcao extends StatelessWidget {
  const _Opcao({required this.nome, required this.icone, required this.ligada, required this.cor, required this.aoTocar});
  final String nome;
  final IconData icone;
  final bool ligada;
  final Color cor;
  final VoidCallback? aoTocar;
  @override
  Widget build(BuildContext context) {
    final tinta = ligada ? const Color(0xFF12181C) : Cores.texto;
    return Botao3D(
      rotulo: nome,
      largura: double.infinity,
      altura: 66,
      raio: 20,
      cor: ligada ? cor : Cores.peca,
      aoTocar: aoTocar,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 22, color: tinta),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(nome, style: letra(13, peso: 600, cor: tinta)),
          ),
        ],
      ),
    );
  }
}

/// Botão giratório da temperatura, com o liga e desliga no centro.
class BotaoTemperatura extends StatefulWidget {
  const BotaoTemperatura(this.c, {super.key, required this.lado});
  final ControleAr c;
  final double lado;
  @override
  State<BotaoTemperatura> createState() => _BotaoTemperaturaState();
}

class _BotaoTemperaturaState extends State<BotaoTemperatura> {
  static const _inicio = .75 * math.pi, _volta = 1.5 * math.pi;
  bool _girando = false;

  void _girar(Offset p) {
    final d = p - Offset(widget.lado / 2, widget.lado / 2);
    if (d.distance < widget.lado * .24) return;
    var a = (d.direction - _inicio) % (2 * math.pi);
    if (a > _volta) a = a > _volta + (2 * math.pi - _volta) / 2 ? 0 : _volta;
    final t = ControleAr.minimo + (a / _volta * (ControleAr.maximo - ControleAr.minimo)).round();
    // Passar pelo vão de baixo não pode pular de 16 pra 30.
    if ((t - widget.c.alvo).abs() > 6 || t == widget.c.alvo) return;
    HapticFeedback.selectionClick();
    widget.c.definirAlvo(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final pode = c.conectado && c.ligado;
    final inclinacao = Inclinacao.de(context);
    final fracao = (c.alvo - ControleAr.minimo) / (ControleAr.maximo - ControleAr.minimo);
    return Semantics(
      slider: true,
      label: 'Temperatura',
      value: '${c.alvo} graus',
      increasedValue: '${c.alvo + 1} graus',
      decreasedValue: '${c.alvo - 1} graus',
      onIncrease: pode ? () => c.definirAlvo(c.alvo + 1) : null,
      onDecrease: pode ? () => c.definirAlvo(c.alvo - 1) : null,
      child: GestureDetector(
        onPanStart: pode ? (d) => setState(() => _girando = true) : null,
        onPanUpdate: pode ? (d) => _girar(d.localPosition) : null,
        onPanEnd: pode ? (_) => setState(() => _girando = false) : null,
        child: SizedBox.square(
          dimension: widget.lado,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fracao),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, f, miolo) =>
                CustomPaint(painter: _Arco(f, pode ? corDoModo(c.modo) : Cores.apagado.withValues(alpha: .4), pode), child: miolo),
            child: Center(
              child: ListenableBuilder(
                listenable: inclinacao,
                builder: (_, _) => AnimatedScale(
                  scale: _girando ? 1.03 : 1,
                  duration: const Duration(milliseconds: 180),
                  child: Bloco3D(
                    largura: widget.lado * .66,
                    altura: widget.lado * .66,
                    espessura: 28,
                    relevo: .5,
                    raio: widget.lado,
                    corLado: const Color(0xFF41464C),
                    giroX: inclinacao.value.dy * .16,
                    giroY: inclinacao.value.dx * .2,
                    frente: Material(
                      color: Colors.transparent,
                      child: Ink(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF383C42), Color(0xFF1E2023)],
                          ),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: c.conectado
                              ? () {
                                  HapticFeedback.mediumImpact();
                                  c.alternar();
                                }
                              : null,
                          child: Semantics(
                            button: true,
                            label: c.ligado ? 'Desligar o ar' : 'Ligar o ar',
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  c.ligado ? '${c.alvo}°' : '–',
                                  style: letra(widget.lado * .24, peso: 560, cor: pode ? Cores.texto : Cores.apagado, altura: 1),
                                ),
                                SizedBox(height: widget.lado * .02),
                                Icon(Icons.power_settings_new_rounded, size: widget.lado * .1, color: c.ligado ? corDoModo(c.modo) : Cores.apagado),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Arco extends CustomPainter {
  const _Arco(this.f, this.cor, this.pode);
  final double f;
  final Color cor;
  final bool pode;

  @override
  void paint(Canvas canvas, Size s) {
    const inicio = _BotaoTemperaturaState._inicio, volta = _BotaoTemperaturaState._volta;
    final centro = s.center(Offset.zero), raio = s.width / 2 - 12;
    final area = Rect.fromCircle(center: centro, radius: raio);
    final trilho = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 18;
    canvas.drawArc(area, inicio, volta, false, trilho..color = Colors.black.withValues(alpha: .4));
    if (pode) canvas.drawArc(area, inicio, math.max(.001, volta * f), false, trilho..color = cor);
    const passos = ControleAr.maximo - ControleAr.minimo;
    for (var i = 0; i <= passos; i++) {
      final a = inicio + volta * i / passos;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        centro + d * (raio - 20),
        centro + d * (raio - (i % 7 == 0 ? 28 : 24)),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Cores.apagado.withValues(alpha: i / passos <= f && pode ? .9 : .3),
      );
    }
    final a = inicio + volta * f;
    final p = centro + Offset(math.cos(a), math.sin(a)) * raio;
    canvas.drawCircle(
      p + const Offset(0, 3),
      14,
      Paint()
        ..color = Colors.black45
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(p, 13, Paint()..color = pode ? Cores.texto : Cores.apagado);
  }

  @override
  bool shouldRepaint(_Arco o) => o.f != f || o.cor != cor || o.pode != pode;
}

/// Primeira conexão: pela conta do Google Home ou, pra quem tem, pela chave do aparelho.
class _Conectar extends StatefulWidget {
  const _Conectar(this.aparelho);
  final Aparelho aparelho;
  @override
  State<_Conectar> createState() => _ConectarState();
}

class _ConectarState extends State<_Conectar> {
  String? _fazendo;
  String? _falha;

  Future<void> _peloGoogle() async {
    final casa = context.read<Casa>();
    final google = GoogleHome.eu;
    setState(() {
      _falha = null;
      _fazendo = 'Esperando sua autorização...';
    });
    try {
      if (!await google.autorizar()) {
        _parar('Você não autorizou. Sem isso o ar não aparece aqui.');
        return;
      }
      if (!mounted) return;
      setState(() => _fazendo = 'Procurando o ar no Google Home...\nA primeira vez pode levar 1 minuto.');
      google.escutar(denovo: true);
      final ares = await google.esperarAres();
      if (!mounted) return;
      if (ares.isEmpty) {
        _parar('O Google Home não mostrou nenhum ar. Confere se ele aparece no app Google Home, na casa que você escolheu.');
        return;
      }
      final escolhido = ares.length == 1 ? ares.first : await _qual(ares);
      if (escolhido == null) return _parar(null);
      await casa.ligarPeloGoogle(widget.aparelho, escolhido.id);
    } on PlatformException catch (e) {
      _parar(e.message ?? 'O Google Home não respondeu.');
    }
  }

  void _parar(String? falha) {
    if (!mounted) return;
    setState(() {
      _fazendo = null;
      _falha = falha;
    });
  }

  Future<ArVisto?> _qual(List<ArVisto> ares) => showDialog<ArVisto>(
    context: context,
    builder: (contexto) => SimpleDialog(
      title: const Text('Qual deles é este?'),
      children: [
        for (final a in ares)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(contexto, a),
            child: Text(a.nome, style: letra(17)),
          ),
      ],
    ),
  );

  Future<void> _pelaChave() async {
    final casa = context.read<Casa>();
    final chave = await showDialog<String>(context: context, builder: (_) => const _PerguntaChave());
    if (chave != null) await casa.guardarChaveDoAr(widget.aparelho, chave);
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
    children: [
      Text('Conectar o ar', style: letra(32, peso: 660, largura: 106)),
      const SizedBox(height: 10),
      Text('Se o ar já está no seu Google Home, é só autorizar. Funciona até longe de casa.', style: letra(17, cor: Cores.apagado, altura: 1.4)),
      const SizedBox(height: 28),
      if (_fazendo case final f?)
        Column(
          children: [
            const CircularProgressIndicator(color: Cores.frio),
            const SizedBox(height: 16),
            Text(f, textAlign: TextAlign.center, style: letra(16, altura: 1.4)),
          ],
        )
      else
        Botao3D(
          rotulo: 'Conectar pelo Google Home',
          largura: double.infinity,
          raio: 22,
          cor: Cores.frio,
          brilho: Cores.frio,
          aoTocar: () => unawaited(_peloGoogle()),
          child: Text('Conectar pelo Google Home', style: letra(18, peso: 700, cor: const Color(0xFF08222E))),
        ),
      if (_falha case final f?) ...[const SizedBox(height: 18), Text(f, style: letra(16, cor: Cores.luz, altura: 1.4))],
      const SizedBox(height: 20),
      TextButton(onPressed: _fazendo == null ? _pelaChave : null, child: const Text('Tenho a chave do aparelho')),
    ],
  );
}

class _PerguntaChave extends StatefulWidget {
  const _PerguntaChave();
  @override
  State<_PerguntaChave> createState() => _PerguntaChaveState();
}

class _PerguntaChaveState extends State<_PerguntaChave> {
  final _chave = TextEditingController();

  @override
  void initState() {
    super.initState();
    _chave.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _chave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Chave do ar'),
    content: TextField(
      controller: _chave,
      autofocus: true,
      maxLength: 16,
      autocorrect: false,
      enableSuggestions: false,
      decoration: const InputDecoration(labelText: 'Chave de 16 caracteres'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _chave.text.length == 16 ? () => Navigator.pop(context, _chave.text) : null, child: const Text('Conectar')),
    ],
  );
}
