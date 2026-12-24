import 'package:flutter/material.dart';

abstract final class Cores {
  static const parede = Color(0xFF191B1E);
  static const chao = Color(0xFF0C0D0F);
  static const peca = Color(0xFF24272B);
  static const pecaAlta = Color(0xFF32363B);
  static const texto = Color(0xFFF4F1EA);
  static const apagado = Color(0xFF9A9DA1);
  static const luz = Color(0xFFFFC46B);
  static const frio = Color(0xFF7FD4F5);
  static const quente = Color(0xFFFF8F5E);
  static const erro = Color(0xFFFF7A6B);
}

TextStyle letra(double tamanho, {double peso = 500, double largura = 100, Color cor = Cores.texto, double? altura}) => TextStyle(
  fontFamily: 'Archivo',
  fontSize: tamanho,
  color: cor,
  height: altura,
  letterSpacing: tamanho > 30 ? -.02 * tamanho : 0,
  fontVariations: [FontVariation('wght', peso), FontVariation('wdth', largura)],
);

ThemeData temaDoApp() => ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'Archivo',
  scaffoldBackgroundColor: Cores.chao,
  colorScheme: ColorScheme.fromSeed(seedColor: Cores.luz, brightness: Brightness.dark, surface: Cores.parede, primary: Cores.luz, error: Cores.erro),
  splashFactory: InkSparkle.splashFactory,
  snackBarTheme: SnackBarThemeData(
    backgroundColor: Cores.pecaAlta,
    contentTextStyle: letra(16),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
  ),
);

/// Espaço que a barra do sistema e o teclado ocupam embaixo.
double folgaEmbaixo(BuildContext context) {
  final mq = MediaQuery.of(context);
  return mq.viewInsets.bottom + mq.padding.bottom;
}
