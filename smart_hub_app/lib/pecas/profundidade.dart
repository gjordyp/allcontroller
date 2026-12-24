import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../tema.dart';

/// Inclinação do celular, já suavizada, de -1 a 1 em cada eixo.
class Inclinacao extends StatefulWidget {
  const Inclinacao({super.key, required this.child});
  final Widget child;

  static ValueNotifier<Offset> de(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_InclinacaoHerdada>()!.notifier!;

  @override
  State<Inclinacao> createState() => _InclinacaoState();
}

class _InclinacaoHerdada extends InheritedNotifier<ValueNotifier<Offset>> {
  const _InclinacaoHerdada({required super.notifier, required super.child});
  @override
  bool updateShouldNotify(covariant InheritedNotifier<ValueNotifier<Offset>> _) => false;
}

class _InclinacaoState extends State<Inclinacao> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _valor = _Silencioso(Offset.zero);
  StreamSubscription<AccelerometerEvent>? _sensor;
  late final Ticker _relogio = createTicker(_quadro);
  Offset _alvo = Offset.zero;
  double? _repouso;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ouvir();
  }

  void _ouvir() {
    _sensor ??= accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(
      (e) {
        // A posição em que a pessoa segura o celular vira o centro, devagar.
        final repouso = _repouso = (_repouso ?? e.y) * .98 + e.y * .02;
        _alvo = Offset((-e.x / 5).clamp(-1, 1), ((e.y - repouso) / 4).clamp(-1, 1));
        if (!_relogio.isActive && (_alvo - _valor.value).distance > .02) _relogio.start();
      },
      onError: (_) {},
      cancelOnError: true,
    );
  }

  void _quadro(Duration _) {
    final novo = Offset.lerp(_valor.value, _alvo, .12)!;
    _valor.value = novo;
    if ((novo - _alvo).distance < .004) _relogio.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) {
      _ouvir();
    } else {
      unawaited(_sensor?.cancel());
      _sensor = null;
      _relogio.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sensor?.cancel());
    _relogio.dispose();
    _valor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _InclinacaoHerdada(notifier: _valor, child: widget.child);
}

class _Silencioso extends ValueNotifier<Offset> {
  _Silencioso(super.value);
}

/// Um bloco com espessura de verdade: fatias empilhadas em profundidade.
class Bloco3D extends StatelessWidget {
  const Bloco3D({
    super.key,
    required this.largura,
    required this.altura,
    required this.espessura,
    required this.frente,
    this.giroX = 0,
    this.giroY = 0,
    this.raio = 14,
    this.relevo = 0,
    this.corLado = const Color(0xFF3A3E44),
    this.corFundo = const Color(0xFF0A0B0C),
  });

  final double largura, altura, espessura, giroX, giroY, raio;

  /// Quanto o lado aparece embaixo mesmo com a peça de frente.
  final double relevo;
  final Color corLado, corFundo;
  final Widget frente;

  @override
  Widget build(BuildContext context) {
    final base = Matrix4.identity()
      ..setEntry(3, 2, .0011)
      ..rotateX(giroX)
      ..rotateY(giroY);
    final fatias = (espessura / 2).ceil();
    Matrix4 em(double z) => base.clone()..translateByDouble(0, (z + espessura / 2) * relevo, z, 1);
    return SizedBox(
      width: largura,
      height: altura,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < fatias; i++)
            Transform(
              alignment: Alignment.center,
              transform: em(espessura / 2 - i * 2),
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color.lerp(corFundo, corLado, i / fatias), borderRadius: BorderRadius.circular(raio)),
              ),
            ),
          Transform(
            alignment: Alignment.center,
            transform: em(-espessura / 2),
            child: ClipRRect(borderRadius: BorderRadius.circular(raio), child: frente),
          ),
        ],
      ),
    );
  }
}

/// Botão com relevo: afunda ao toque e volta com mola.
class Botao3D extends StatefulWidget {
  const Botao3D({
    super.key,
    required this.child,
    required this.aoTocar,
    required this.rotulo,
    this.repetir = false,
    this.largura = 64,
    this.altura = 64,
    this.raio,
    this.cor = Cores.pecaAlta,
    this.brilho,
  });

  final Widget child;
  final VoidCallback? aoTocar;
  final String rotulo;
  final bool repetir;
  final double largura, altura;
  final double? raio;
  final Color cor;
  final Color? brilho;

  @override
  State<Botao3D> createState() => _Botao3DState();
}

class _Botao3DState extends State<Botao3D> with SingleTickerProviderStateMixin {
  late final _fundo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 70),
    reverseDuration: const Duration(milliseconds: 260),
  );
  late final _curva = CurvedAnimation(parent: _fundo, curve: Curves.easeOut, reverseCurve: Curves.easeInBack);
  Timer? _segura;
  bool _repetiu = false;

  void _desceu(_) {
    _fundo.forward();
    _repetiu = false;
    if (widget.repetir) {
      _segura = Timer(const Duration(milliseconds: 380), () {
        _segura = Timer.periodic(const Duration(milliseconds: 110), (_) {
          _repetiu = true;
          HapticFeedback.selectionClick();
          widget.aoTocar?.call();
        });
      });
    }
  }

  void _subiu() {
    _segura?.cancel();
    if (!mounted) return;
    // Garante que o toque rápido também aparece afundando.
    _fundo.forward().then((_) => mounted ? _fundo.reverse() : null);
  }

  @override
  void dispose() {
    _segura?.cancel();
    _curva.dispose();
    _fundo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.aoTocar != null;
    final cor = ativo ? widget.cor : Color.lerp(widget.cor, Cores.peca, .82)!;
    final raio = BorderRadius.circular(widget.raio ?? math.min(widget.largura, widget.altura) / 2);
    return Semantics(
      button: true,
      enabled: ativo,
      label: widget.rotulo,
      excludeSemantics: true,
      onTap: widget.aoTocar,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: ativo ? _desceu : null,
        onTapUp: ativo ? (_) => _subiu() : null,
        onTapCancel: ativo ? _subiu : null,
        onTap: ativo
            ? () {
                if (_repetiu) return;
                HapticFeedback.lightImpact();
                widget.aoTocar!();
              }
            : null,
        child: AnimatedBuilder(
          animation: _curva,
          builder: (_, filho) {
            final f = _curva.value.clamp(0.0, 1.0);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(1 - .045 * f, 1 - .045 * f, 1)..setTranslationRaw(0, 4 * f, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: raio,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(Color.lerp(cor, Colors.white, .10), cor, f)!, Color.lerp(cor, Colors.black, .22)!],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .5 - .25 * f),
                      offset: Offset(0, 8 - 6 * f),
                      blurRadius: 16 - 10 * f,
                    ),
                    if (ativo && widget.brilho != null)
                      BoxShadow(color: widget.brilho!.withValues(alpha: .35), blurRadius: 28, offset: const Offset(0, 6)),
                  ],
                ),
                child: filho,
              ),
            );
          },
          child: SizedBox(
            width: widget.largura,
            height: widget.altura,
            child: Center(
              child: Opacity(opacity: ativo ? 1 : .45, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
