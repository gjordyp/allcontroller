import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controles/controle_tv.dart';
import '../tema.dart';
import 'profundidade.dart';

/// Roda o comando e mostra o que deu errado, em vez de falhar calado.
Future<void> mandar(BuildContext context, Future<void> Function() comando) async {
  final aviso = ScaffoldMessenger.of(context);
  try {
    await comando();
  } on FalhaControle catch (e) {
    aviso
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.mensagem), behavior: SnackBarBehavior.floating));
  }
}

/// Barra grossa de volume; vira botões + e - nas TVs que não aceitam valor exato.
class BarraVolume extends StatefulWidget {
  const BarraVolume(this.c, {super.key});
  final ControleTv c;
  @override
  State<BarraVolume> createState() => _BarraVolumeState();
}

class _BarraVolumeState extends State<BarraVolume> {
  double? _arrasto;
  Timer? _envio;
  int? _ultimo;

  void _arrastou(double x, double largura) {
    final v = (x / largura).clamp(0.0, 1.0);
    final inteiro = (v * 100).round();
    if (_ultimo != null && (inteiro ~/ 5) != (_ultimo! ~/ 5)) HapticFeedback.selectionClick();
    _ultimo = inteiro;
    setState(() => _arrasto = v);
    _envio ??= Timer(const Duration(milliseconds: 90), () {
      _envio = null;
      if (mounted && _ultimo != null) unawaited(mandar(context, () => widget.c.definirVolume(_ultimo!)));
    });
  }

  @override
  void dispose() {
    _envio?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final ligada = c.energia == Energia.ligada;
    if (!c.volumeExato) {
      Widget botao(IconData i, String r, Tecla t) => Expanded(
        child: Botao3D(
          rotulo: r,
          repetir: true,
          largura: double.infinity,
          raio: 24,
          aoTocar: ligada ? () => mandar(context, () => c.tecla(t)) : null,
          child: Icon(i, size: 28),
        ),
      );
      return Row(
        children: [
          botao(Icons.remove_rounded, 'Diminuir volume', Tecla.volumeMenos),
          const SizedBox(width: 12),
          botao(Icons.add_rounded, 'Aumentar volume', Tecla.volumeMais),
        ],
      );
    }
    final valor = _arrasto ?? (c.volume ?? 0) / 100;
    final mostrado = (valor * 100).round();
    return Semantics(
      slider: true,
      label: 'Volume',
      value: '$mostrado',
      increasedValue: '${(mostrado + 5).clamp(0, 100)}',
      decreasedValue: '${(mostrado - 5).clamp(0, 100)}',
      onIncrease: ligada ? () => mandar(context, () => c.definirVolume((mostrado + 5).clamp(0, 100))) : null,
      onDecrease: ligada ? () => mandar(context, () => c.definirVolume((mostrado - 5).clamp(0, 100))) : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, caixa) {
          final l = caixa.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: ligada ? (d) => _arrastou(d.localPosition.dx, l) : null,
            onHorizontalDragEnd: ligada
                ? (_) {
                    final v = _ultimo;
                    _envio?.cancel();
                    _envio = null;
                    if (v != null) {
                      unawaited(mandar(context, () => c.definirVolume(v)).whenComplete(() => mounted ? setState(() => _arrasto = null) : null));
                    }
                  }
                : null,
            child: AnimatedOpacity(
              opacity: ligada ? 1 : .4,
              duration: const Duration(milliseconds: 250),
              child: Container(
                height: 64,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .34), borderRadius: BorderRadius.circular(24)),
                child: Stack(
                  children: [
                    AnimatedContainer(
                      duration: Duration(milliseconds: _arrasto == null ? 240 : 0),
                      curve: Curves.easeOutCubic,
                      width: l * valor,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: c.mudo ? const [Color(0xFF565A5F), Color(0xFF44484C)] : const [Color(0xFFFFD592), Color(0xFFF2AE4B)],
                        ),
                      ),
                    ),
                    _Rotulo(cor: Cores.texto, volume: mostrado, mudo: c.mudo),
                    if (!c.mudo)
                      ClipRect(
                        clipper: _Ate(l * valor),
                        child: _Rotulo(cor: const Color(0xFF2B1D05), volume: mostrado, mudo: false),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Ate extends CustomClipper<Rect> {
  const _Ate(this.x);
  final double x;
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, x, s.height);
  @override
  bool shouldReclip(_Ate o) => o.x != x;
}

class _Rotulo extends StatelessWidget {
  const _Rotulo({required this.cor, required this.volume, required this.mudo});
  final Color cor;
  final int volume;
  final bool mudo;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Icon(mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: cor),
          const Spacer(),
          Text(mudo ? 'Mudo' : '$volume', style: letra(22, peso: 680, cor: cor)),
        ],
      ),
    ),
  );
}
