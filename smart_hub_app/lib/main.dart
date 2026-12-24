import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'estado/casa.dart';
import 'pecas/profundidade.dart';
import 'telas/inicio.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['Archivo'], 'Copyright The Archivo Project Authors. SIL Open Font License 1.1 (openfontlicense.org).');
  });
  final casa = Casa(await SharedPreferences.getInstance());
  unawaited(casa.abrir());
  runApp(ChangeNotifierProvider.value(value: casa, child: const AllController()));
}

class AllController extends StatelessWidget {
  const AllController({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AllController',
    debugShowCheckedModeBanner: false,
    theme: temaDoApp(),
    builder: (_, filho) => Inclinacao(child: filho!),
    home: const TelaInicio(),
  );
}
