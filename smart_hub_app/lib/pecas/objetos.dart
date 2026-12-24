import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controles/ar.dart';
import '../controles/controle_tv.dart';
import '../modelos/aparelho.dart';
import '../tema.dart';
import 'icone_app.dart';
import 'profundidade.dart';

/// A cor que o aparelho joga na sala. Nulo = apagado.
Color? luzDaTv(ControleTv c) => switch (c.energia) {
  Energia.ligada => _clara(c.aberto?.cor),
  Energia.conectando => Cores.luz.withValues(alpha: .4),
  Energia.desligada => null,
};

/// Cor de app muito escura não ilumina nada: sobe a claridade sem mudar o tom.
Color _clara(int? cor) {
  final h = HSLColor.fromColor(cor == null ? Cores.luz : Color(cor));
  if (h.saturation < .15) return Cores.luz;
  return h.withLightness(h.lightness.clamp(.55, .75)).toColor();
}

Color? luzDoAr(ControleAr c) => !c.ligado ? null : corDoModo(c.modo);

Color corDoModo(ModoAr m) => switch (m) {
  ModoAr.quente => Cores.quente,
  ModoAr.seco => const Color(0xFFE9D39A),
  ModoAr.vento => const Color(0xFFCFE8DF),
  ModoAr.auto => const Color(0xFFA9DDC0),
  ModoAr.frio => Cores.frio,
};

/// Parede, chão e a luz do aparelho batendo neles.
class Sala extends StatelessWidget {
  const Sala({super.key, required this.luz, this.horizonte = .62, required this.child});
  final Color? luz;
  final double horizonte;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alvo = luz ?? Cores.luz.withValues(alpha: 0);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: alvo),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (_, cor, _) => CustomPaint(painter: _SalaPintura(cor!, horizonte)),
          ),
        ),
        child,
      ],
    );
  }
}

class _SalaPintura extends CustomPainter {
  const _SalaPintura(this.luz, this.horizonte);
  final Color luz;
  final double horizonte;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height * horizonte;
    final parede = Rect.fromLTWH(0, 0, s.width, y), chao = Rect.fromLTRB(0, y, s.width, s.height);
    canvas.drawRect(
      parede,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Cores.chao, Cores.parede],
        ).createShader(parede),
    );
    canvas.drawRect(
      chao,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF131517), Cores.chao],
        ).createShader(chao),
    );
    if (luz.a == 0) return;
    final centro = Offset(s.width / 2, y * .62);
    canvas.drawRect(
      parede,
      Paint()
        ..shader = RadialGradient(
          colors: [
            luz.withValues(alpha: luz.a * .34),
            luz.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: centro, radius: s.width * .85)),
    );
    // No chão a luz vira uma poça achatada, que dá a noção de profundidade.
    canvas.save();
    canvas.clipRect(chao);
    canvas.translate(s.width / 2, y);
    canvas.scale(1, .32);
    canvas.drawCircle(
      Offset.zero,
      s.width * .75,
      Paint()
        ..shader = RadialGradient(
          colors: [
            luz.withValues(alpha: luz.a * .42),
            luz.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: s.width * .75)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SalaPintura o) => o.luz != luz || o.horizonte != horizonte;
}

class ObjetoAparelho extends StatelessWidget {
  const ObjetoAparelho({super.key, required this.aparelho, required this.controle, required this.largura, this.giro = 0, this.vivo = true});
  final Aparelho aparelho;
  final Listenable controle;
  final double largura;
  final double giro;

  /// Só o aparelho em foco anima, os vizinhos ficam parados.
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final inclinacao = Inclinacao.de(context);
    return ListenableBuilder(
      listenable: Listenable.merge([controle, inclinacao]),
      builder: (context, _) {
        final i = inclinacao.value;
        // Nunca totalmente de frente: é a quina que mostra que ele tem corpo.
        final gx = i.dy * .14 - .05, gy = giro + i.dx * .22 - .2;
        final c = controle;
        return c is ControleTv
            ? _Tv(c, aparelho: aparelho, largura: largura, giroX: gx, giroY: gy, vivo: vivo)
            : _Ar(c as ControleAr, largura: largura, giroX: gx, giroY: gy, vivo: vivo);
      },
    );
  }
}

class _Tv extends StatelessWidget {
  const _Tv(this.c, {required this.aparelho, required this.largura, required this.giroX, required this.giroY, required this.vivo});
  final ControleTv c;
  final Aparelho aparelho;
  final double largura, giroX, giroY;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final altura = largura * .58;
    final luz = luzDaTv(c);
    return SizedBox(
      width: largura,
      height: altura + largura * .1,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          for (final lado in const [-1, 1])
            Positioned(
              top: altura - 4,
              left: largura / 2 + lado * largura * .3 - 3 + math.sin(giroY) * 10,
              child: Transform.rotate(
                angle: -lado * .38,
                child: Container(
                  width: 6,
                  height: largura * .1,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF5B6067), Color(0xFF26292D)]),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          Bloco3D(
            largura: largura,
            altura: altura,
            espessura: 26,
            giroX: giroX,
            giroY: giroY,
            raio: 10,
            corLado: const Color(0xFF555A61),
            frente: ColoredBox(
              color: const Color(0xFF060708),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedOpacity(
                        opacity: luz == null ? 0 : 1,
                        duration: const Duration(milliseconds: 500),
                        child: _Imagem(cor: luz ?? Cores.luz, vivo: vivo && luz != null),
                      ),
                      if (c.energia == Energia.ligada) Center(child: _NaTela(c, largura: largura)),
                      // Reflexo do vidro, que corre quando o celular inclina.
                      Transform.translate(
                        offset: Offset(giroY * largura * .9, 0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: const Alignment(-1, -.6),
                              end: const Alignment(1, .6),
                              stops: const [.32, .42, .52, .56],
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: .07),
                                Colors.white.withValues(alpha: .03),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NaTela extends StatelessWidget {
  const _NaTela(this.c, {required this.largura});
  final ControleTv c;
  final double largura;

  @override
  Widget build(BuildContext context) {
    final app = c.aberto;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (w, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .8, end: 1.0).animate(a), child: w),
      ),
      child: app == null
          ? const SizedBox.shrink()
          : Column(
              key: ValueKey(app.id),
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeApp(app, tamanho: largura * .2),
                SizedBox(height: largura * .03),
                Text(app.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: letra(largura * .05, peso: 620)),
              ],
            ),
    );
  }
}

/// Manchas de luz lentas, como a TV vista de longe.
class _Imagem extends StatefulWidget {
  const _Imagem({required this.cor, required this.vivo});
  final Color cor;
  final bool vivo;
  @override
  State<_Imagem> createState() => _ImagemState();
}

class _ImagemState extends State<_Imagem> with SingleTickerProviderStateMixin {
  late final _tempo = AnimationController(vsync: this, duration: const Duration(seconds: 16));

  void _decidir() {
    final para = !widget.vivo || MediaQuery.disableAnimationsOf(context);
    para ? _tempo.stop() : (_tempo.isAnimating ? null : _tempo.repeat());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _decidir();
  }

  @override
  void didUpdateWidget(_Imagem o) {
    super.didUpdateWidget(o);
    _decidir();
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _Manchas(_tempo, widget.cor), size: Size.infinite),
  );
}

class _Manchas extends CustomPainter {
  _Manchas(this.tempo, this.cor) : super(repaint: tempo);
  final Animation<double> tempo;
  final Color cor;

  @override
  void paint(Canvas canvas, Size s) {
    final h = HSLColor.fromColor(cor);
    Color tom(double giro, double claro) => h.withHue((h.hue + giro) % 360).withLightness(claro).toColor();
    final area = Offset.zero & s;
    canvas.drawRect(area, Paint()..color = tom(0, .16));
    final t = tempo.value * 2 * math.pi;
    void mancha(double x, double y, double r, Color c) {
      final o = Offset(s.width * x, s.height * y), raio = s.width * r;
      canvas.drawRect(
        area,
        Paint()..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: raio)),
      );
    }

    mancha(.25 + .16 * math.sin(t), .3 + .2 * math.cos(t), .55, tom(0, .46));
    mancha(.8 + .12 * math.cos(t * 2), .75 + .15 * math.sin(t), .5, tom(24, .38));
    mancha(.55 + .2 * math.sin(t + 2), .05, .4, tom(-22, .42));
  }

  @override
  bool shouldRepaint(_Manchas o) => o.cor != cor;
}

class _Ar extends StatelessWidget {
  const _Ar(this.c, {required this.largura, required this.giroX, required this.giroY, required this.vivo});
  final ControleAr c;
  final double largura, giroX, giroY;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final altura = largura * .32;
    final cor = luzDoAr(c);
    return SizedBox(
      width: largura,
      height: largura * .68,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: altura - 6,
            left: 0,
            right: 0,
            height: largura * .5,
            child: Vento(
              cor: cor,
              forca: c.vento == 'low'
                  ? .5
                  : c.vento == 'high'
                  ? 1.5
                  : 1,
              vivo: vivo,
            ),
          ),
          Bloco3D(
            largura: largura,
            altura: altura,
            espessura: 40,
            giroX: giroX,
            giroY: giroY,
            raio: 16,
            corLado: const Color(0xFFC9C7C1),
            corFundo: const Color(0xFF7D7C78),
            frente: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF6F4EF), Color(0xFFD9D6CF)]),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: largura * .07,
                    top: altura * .2,
                    child: AnimatedOpacity(
                      opacity: c.ligado ? 1 : .18,
                      duration: const Duration(milliseconds: 300),
                      child: Text('${c.alvo}°', style: letra(altura * .34, peso: 560, cor: const Color(0xFF3B4147))),
                    ),
                  ),
                  // A aleta abre quando o ar liga.
                  Positioned(
                    left: largura * .05,
                    right: largura * .05,
                    bottom: altura * .09,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: c.ligado ? 1 : 0),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeInOutCubic,
                      builder: (_, v, _) => Container(
                        height: altura * .2,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B2F33).withValues(alpha: .25 + .75 * v),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        alignment: Alignment.topCenter,
                        child: Transform(
                          alignment: Alignment.topCenter,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .004)
                            ..rotateX(-1.05 * v),
                          child: Container(
                            height: altura * .19,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFF1EFEA), Color(0xFFCBC8C1)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fitas de ar saindo da aleta, na cor do modo.
class Vento extends StatefulWidget {
  const Vento({super.key, required this.cor, this.forca = 1, this.vivo = true});
  final Color? cor;
  final double forca;
  final bool vivo;
  @override
  State<Vento> createState() => _VentoState();
}

class _VentoState extends State<Vento> with SingleTickerProviderStateMixin {
  late final _tempo = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  void _decidir() {
    final para = !widget.vivo || widget.cor == null || MediaQuery.disableAnimationsOf(context);
    para ? _tempo.stop() : (_tempo.isAnimating ? null : _tempo.repeat());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _decidir();
  }

  @override
  void didUpdateWidget(Vento o) {
    super.didUpdateWidget(o);
    _decidir();
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: widget.cor == null ? 0 : 1,
    duration: const Duration(milliseconds: 700),
    child: RepaintBoundary(
      child: CustomPaint(painter: _Fitas(_tempo, widget.cor ?? Cores.frio, widget.forca), size: Size.infinite),
    ),
  );
}

class _Fitas extends CustomPainter {
  _Fitas(this.tempo, this.cor, this.forca) : super(repaint: tempo);
  final Animation<double> tempo;
  final Color cor;
  final double forca;

  @override
  void paint(Canvas canvas, Size s) {
    const n = 6;
    // Voltas inteiras por ciclo, pra animação recomeçar sem pulo.
    final voltas = (3 * forca).round().clamp(1, 5);
    for (var i = 0; i < n; i++) {
      final lado = (i / (n - 1) - .5) * 2;
      final fase = tempo.value * 2 * math.pi * voltas + i * 1.7;
      final x0 = s.width * (.5 + lado * .4), x1 = s.width * (.5 + lado * .56);
      final caminho = Path()..moveTo(x0, 0);
      const partes = 14;
      for (var p = 1; p <= partes; p++) {
        final f = p / partes;
        caminho.lineTo(x0 + (x1 - x0) * f + math.sin(fase - f * 4) * s.width * .035 * f, s.height * f * (.8 + .2 * math.cos(i * 2.1).abs()));
      }
      canvas.drawPath(
        caminho,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * (.07 + .04 * math.cos(i * 1.3).abs())
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.width * .022)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [cor.withValues(alpha: .5), cor.withValues(alpha: .16), cor.withValues(alpha: 0)],
          ).createShader(Offset.zero & s),
      );
    }
  }

  @override
  bool shouldRepaint(_Fitas o) => o.cor != cor || o.forca != forca;
}
