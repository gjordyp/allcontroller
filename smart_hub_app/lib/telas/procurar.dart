import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../pecas/objetos.dart';
import '../pecas/profundidade.dart';
import '../servicos/descoberta.dart';
import '../tema.dart';

class TelaProcurar extends StatefulWidget {
  const TelaProcurar({super.key});
  @override
  State<TelaProcurar> createState() => _TelaProcurarState();
}

class _TelaProcurarState extends State<TelaProcurar> with SingleTickerProviderStateMixin {
  late final _giro = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late Descoberta _busca;
  final _achados = <Aparelho>[];
  bool _procurando = true;

  @override
  void initState() {
    super.initState();
    unawaited(_comecar());
  }

  Future<void> _comecar() async {
    _giro.repeat();
    final d = _busca = Descoberta();
    d.achados.listen((a) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _achados.add(a));
    });
    await d.procurar();
    // O ar se anuncia a cada poucos segundos: espera um pouco mais por ele.
    await Future<void>.delayed(const Duration(seconds: 8));
    if (mounted && _busca == d) {
      _giro.stop();
      setState(() => _procurando = false);
    }
  }

  void _denovo() {
    _busca.fechar();
    setState(() {
      _achados.clear();
      _procurando = true;
    });
    unawaited(_comecar());
  }

  @override
  void dispose() {
    _busca.fechar();
    _giro.dispose();
    super.dispose();
  }

  Future<void> _porIp() async {
    final ip = await showDialog<String>(context: context, builder: (_) => const _PerguntaIp());
    if (ip != null && mounted) await _busca.procurarEm(ip);
  }

  @override
  Widget build(BuildContext context) {
    final casa = context.watch<Casa>();
    final salvos = {for (final a in casa.aparelhos) a.id};
    return Scaffold(
      body: Sala(
        luz: _procurando ? Cores.luz : null,
        horizonte: .3,
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const BackButton(),
                  Expanded(child: Text('Procurar aparelhos', style: letra(19, peso: 640))),
                  IconButton(tooltip: 'Digitar o IP', icon: const Icon(Icons.dialpad_rounded), onPressed: _porIp),
                  const SizedBox(width: 4),
                ],
              ),
              SizedBox(
                height: MediaQuery.sizeOf(context).height * .27,
                child: Center(
                  child: ListenableBuilder(
                    listenable: Inclinacao.de(context),
                    builder: (context, filho) => Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0014)
                        ..rotateX(-1.02 + Inclinacao.de(context).value.dy * .1)
                        ..rotateY(Inclinacao.de(context).value.dx * .15),
                      child: filho,
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(size: const Size.square(300), painter: _Radar(_giro, _achados.length, _procurando)),
                    ),
                  ),
                ),
              ),
              Text(
                _procurando
                    ? 'Olhando a rede...'
                    : _achados.isEmpty
                    ? 'Não achei nada nesse Wi-Fi'
                    : _achados.length == 1
                    ? 'Achei 1 aparelho'
                    : 'Achei ${_achados.length} aparelhos',
                style: letra(22, peso: 640),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    for (final a in _achados) _Achado(key: ValueKey(a.id), a, salvo: salvos.contains(a.id)),
                    if (!_procurando && _achados.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Confere se o celular está no Wi-Fi de casa e se a TV está ligada.',
                          textAlign: TextAlign.center,
                          style: letra(16, cor: Cores.apagado, altura: 1.4),
                        ),
                      ),
                  ],
                ),
              ),
              if (!_procurando)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Botao3D(
                    rotulo: 'Procurar de novo',
                    largura: double.infinity,
                    raio: 22,
                    aoTocar: _denovo,
                    child: Text('Procurar de novo', style: letra(17, peso: 660)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Achado extends StatelessWidget {
  const _Achado(this.a, {super.key, required this.salvo});
  final Aparelho a;
  final bool salvo;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    builder: (_, v, filho) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: filho),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      leading: Icon(a.ehAr ? Icons.ac_unit_rounded : Icons.tv_rounded, size: 30, color: a.ehAr ? Cores.frio : Cores.luz),
      title: Text(a.nome, style: letra(18, peso: 620)),
      subtitle: Text(a.ehAr ? 'Tuya, o sistema do ar Philco' : a.modelo ?? a.marca.nome, style: letra(14, cor: Cores.apagado)),
      trailing: salvo
          ? const Icon(Icons.check_circle_rounded, color: Cores.luz, semanticLabel: 'Já adicionado')
          : FilledButton(onPressed: () => adicionarAparelho(context, a), child: const Text('Adicionar')),
    ),
  );
}

Future<void> adicionarAparelho(BuildContext context, Aparelho a) async {
  final casa = context.read<Casa>();
  final nome = await showDialog<String>(
    context: context,
    builder: (_) => PerguntaNome(inicial: a.nome),
  );
  if (nome != null) await casa.adicionar(a, nome: nome);
}

class PerguntaNome extends StatefulWidget {
  const PerguntaNome({super.key, required this.inicial});
  final String inicial;
  @override
  State<PerguntaNome> createState() => _PerguntaNomeState();
}

class _PerguntaNomeState extends State<PerguntaNome> {
  late final _nome = TextEditingController(text: widget.inicial)..selection = TextSelection(baseOffset: 0, extentOffset: widget.inicial.length);

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _pronto() {
    final n = _nome.text.trim();
    if (n.isNotEmpty) Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Como você chama ele?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(controller: _nome, autofocus: true, maxLength: 30, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => _pronto()),
        Wrap(
          spacing: 8,
          children: [
            for (final n in const ['Sala', 'Quarto', 'Cozinha']) ActionChip(label: Text(n), onPressed: () => _nome.text = n),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _pronto, child: const Text('Salvar')),
    ],
  );
}

class _PerguntaIp extends StatefulWidget {
  const _PerguntaIp();
  @override
  State<_PerguntaIp> createState() => _PerguntaIpState();
}

class _PerguntaIpState extends State<_PerguntaIp> {
  final _ip = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _ip.dispose();
    super.dispose();
  }

  void _pronto() {
    final t = _ip.text.trim();
    // Só endereço de rede de casa: o app não fala com a internet aberta.
    final casa = RegExp(r'^(192\.168\.\d{1,3}|10\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3})\.\d{1,3}$');
    if (casa.hasMatch(t) && t.split('.').every((p) => int.parse(p) < 256)) {
      Navigator.pop(context, t);
    } else {
      setState(() => _erro = 'Digita um IP da sua rede, tipo 192.168.1.20');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('IP do aparelho'),
    content: TextField(
      controller: _ip,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(errorText: _erro, errorMaxLines: 2),
      onSubmitted: (_) => _pronto(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _pronto, child: const Text('Procurar')),
    ],
  );
}

class _Radar extends CustomPainter {
  _Radar(this.giro, this.achados, this.vivo) : super(repaint: giro);
  final Animation<double> giro;
  final int achados;
  final bool vivo;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    canvas.drawCircle(c, r, Paint()..color = Colors.black.withValues(alpha: .35));
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(
        c,
        r * i / 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Cores.luz.withValues(alpha: vivo ? .3 : .14),
      );
    }
    if (vivo) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(giro.value * 2 * math.pi);
      final area = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.drawArc(
        area,
        -1.3,
        1.3,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: 1.3,
            transform: const GradientRotation(-1.3),
            colors: [Cores.luz.withValues(alpha: 0), Cores.luz.withValues(alpha: .55)],
          ).createShader(area),
      );
      canvas.restore();
    }
    for (var i = 0; i < achados; i++) {
      final a = i * 2.4 + .6, d = r * (.42 + .2 * (i % 3));
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      canvas.drawCircle(
        p,
        22,
        Paint()
          ..shader = RadialGradient(
            colors: [Cores.luz.withValues(alpha: .7), Cores.luz.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: p, radius: 22)),
      );
      canvas.drawCircle(p, 7, Paint()..color = Cores.texto);
    }
  }

  @override
  bool shouldRepaint(_Radar o) => o.achados != achados || o.vivo != vivo;
}
