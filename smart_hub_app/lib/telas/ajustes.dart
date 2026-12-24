import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../tema.dart';
import 'cenas.dart';
import 'inicio.dart';
import 'procurar.dart';

class TelaAjustes extends StatelessWidget {
  const TelaAjustes({super.key});

  @override
  Widget build(BuildContext context) {
    final casa = context.watch<Casa>();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Ajustes', style: letra(19, peso: 640)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 24 + folgaEmbaixo(context)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text('Aparelhos', style: letra(26, peso: 660, largura: 106)),
          ),
          if (casa.aparelhos.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Nenhum aparelho ainda.', style: letra(16, cor: Cores.apagado)),
            ),
          for (final a in casa.aparelhos)
            ListTile(
              leading: Icon(a.ehAr ? Icons.ac_unit_rounded : Icons.tv_rounded, color: a.ehAr ? Cores.frio : Cores.luz),
              title: Text(a.nome, style: letra(18, peso: 600)),
              subtitle: Text(
                '${a.ehAr ? 'Ar-condicionado' : a.marca.nome}, ${a.googleId == null ? a.ip : 'pelo Google Home'}',
                style: letra(14, cor: Cores.apagado),
              ),
              trailing: PopupMenuButton<void Function()>(
                tooltip: 'Opções de ${a.nome}',
                onSelected: (f) => f(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: () => _renomear(context, a), child: const Text('Mudar o nome')),
                  if (a.ehAr)
                    PopupMenuItem(
                      value: () => casa.definirEsquenta(a, !a.esquenta),
                      child: Text(a.esquenta ? 'Esse ar só esfria' : 'Esse ar também esquenta'),
                    ),
                  PopupMenuItem(value: () => _remover(context, a), child: const Text('Remover')),
                ],
              ),
            ),
          if (casa.cenas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
              child: Text('Cenas', style: letra(26, peso: 660, largura: 106)),
            ),
          for (final c in casa.cenas)
            ListTile(
              leading: const Icon(Icons.auto_awesome_motion_rounded, color: Cores.apagado),
              title: Text(c.nome, style: letra(18, peso: 600)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(subir<void>(TelaCena(c))),
            ),
          const SizedBox(height: 32),
          const Center(child: Versao()),
        ],
      ),
    );
  }

  Future<void> _renomear(BuildContext context, Aparelho a) async {
    final casa = context.read<Casa>();
    final nome = await showDialog<String>(
      context: context,
      builder: (_) => PerguntaNome(inicial: a.nome),
    );
    if (nome != null) await casa.renomear(a, nome);
  }

  Future<void> _remover(BuildContext context, Aparelho a) async {
    final casa = context.read<Casa>();
    final sim = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remover ${a.nome}?'),
        content: const Text('Pra usar de novo você vai ter que procurar e conectar outra vez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remover')),
        ],
      ),
    );
    if (sim ?? false) await casa.remover(a);
  }
}

class Versao extends StatelessWidget {
  const Versao({super.key});
  static final _info = PackageInfo.fromPlatform();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _info,
    builder: (_, i) => Text(i.data == null ? '' : 'AllController v${i.data!.version} (${i.data!.buildNumber})', style: letra(14, cor: Cores.apagado)),
  );
}
