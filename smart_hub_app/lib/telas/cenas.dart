import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controles/ar.dart';
import '../estado/casa.dart';
import '../modelos/aparelho.dart';
import '../modelos/cena.dart';
import '../pecas/profundidade.dart';
import '../tema.dart';
import 'inicio.dart';

/// Ideias prontas pra quem ainda não tem cena.
List<Cena> cenasProntas(List<Aparelho> casa) => [
  Cena(
    id: 'dormir',
    nome: 'Dormir',
    passos: [for (final a in casa) a.ehAr ? Passo(a.id, ligar: true, alvo: 23, modo: ModoAr.frio.codigo) : Passo(a.id, ligar: false)],
  ),
  Cena(id: 'sair', nome: 'Sair de casa', passos: [for (final a in casa) Passo(a.id, ligar: false)]),
  Cena(id: 'cinema', nome: 'Cinema', passos: [for (final a in casa.where((a) => !a.ehAr).take(1)) Passo(a.id, ligar: true, volume: 25)]),
];

class FaixaCenas extends StatefulWidget {
  const FaixaCenas({super.key});
  @override
  State<FaixaCenas> createState() => _FaixaCenasState();
}

class _FaixaCenasState extends State<FaixaCenas> {
  String? _rodando;

  Future<void> _rodar(Cena c) async {
    final aviso = ScaffoldMessenger.of(context);
    setState(() => _rodando = c.id);
    final falhas = await context.read<Casa>().rodar(c);
    if (!mounted) return;
    setState(() => _rodando = null);
    unawaited(HapticFeedback.mediumImpact());
    aviso
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(falhas.isEmpty ? '${c.nome}: feito.' : '${c.nome}: sem resposta de ${falhas.join(', ')}.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final casa = context.watch<Casa>();
    Widget pilula(String texto, VoidCallback? aoTocar, {IconData? icone, bool rodando = false, VoidCallback? aoSegurar}) => Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onLongPress: aoSegurar,
        child: Material(
          color: rodando ? Cores.luz : Colors.black.withValues(alpha: .3),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: aoTocar,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icone != null) ...[Icon(icone, size: 20, color: Cores.apagado), const SizedBox(width: 6)],
                  Text(texto, style: letra(15, peso: 600, cor: rodando ? const Color(0xFF2B1D05) : (icone == null ? Cores.texto : Cores.apagado))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 12, 10, 0),
      child: Row(
        children: [
          for (final c in casa.cenas)
            pilula(
              c.nome,
              _rodando == null ? () => _rodar(c) : null,
              rodando: _rodando == c.id,
              aoSegurar: () => Navigator.of(context).push(subir<void>(TelaCena(c))),
            ),
          pilula('Nova cena', () => escolherCena(context), icone: Icons.add_rounded),
        ],
      ),
    );
  }
}

/// Começa de uma ideia pronta ou do zero.
Future<void> escolherCena(BuildContext context) async {
  final casa = context.read<Casa>();
  final prontas = cenasProntas(casa.aparelhos).where((c) => c.passos.isNotEmpty && !casa.cenas.any((x) => x.id == c.id)).toList();
  final nova = Cena(id: DateTime.now().millisecondsSinceEpoch.toString(), nome: '', passos: const []);
  final escolhida = prontas.isEmpty
      ? nova
      : await showModalBottomSheet<Cena>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Cores.peca,
          builder: (folha) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(12, 24, 12, 16 + folgaEmbaixo(folha)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('Nova cena', style: letra(22, peso: 660)),
                ),
                for (final c in [...prontas, nova])
                  ListTile(
                    title: Text(c.nome.isEmpty ? 'Montar do zero' : c.nome, style: letra(18)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(folha, c),
                  ),
              ],
            ),
          ),
        );
  if (escolhida != null && context.mounted) unawaited(Navigator.of(context).push(subir<void>(TelaCena(escolhida))));
}

class TelaCena extends StatefulWidget {
  const TelaCena(this.cena, {super.key});
  final Cena cena;
  @override
  State<TelaCena> createState() => _TelaCenaState();
}

class _TelaCenaState extends State<TelaCena> {
  late final _nome = TextEditingController(text: widget.cena.nome)..addListener(() => setState(() {}));
  late final _passos = {for (final p in widget.cena.passos) p.aparelho: p};

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final casa = context.read<Casa>();
    Navigator.pop(context);
    await casa.guardarCena(Cena(id: widget.cena.id, nome: _nome.text.trim(), passos: [for (final a in casa.aparelhos) ?_passos[a.id]]));
  }

  @override
  Widget build(BuildContext context) {
    final casa = context.watch<Casa>();
    final existe = casa.cenas.any((c) => c.id == widget.cena.id);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(existe ? 'Editar cena' : 'Nova cena', style: letra(19, peso: 640)),
        actions: [
          if (existe)
            IconButton(
              tooltip: 'Apagar cena',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                Navigator.pop(context);
                unawaited(casa.removerCena(widget.cena));
              },
            ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + folgaEmbaixo(context)),
        children: [
          TextField(
            controller: _nome,
            maxLength: 24,
            textCapitalization: TextCapitalization.sentences,
            style: letra(24, peso: 640),
            decoration: InputDecoration(
              filled: true,
              fillColor: Cores.peca,
              hintText: 'Nome da cena',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            ),
          ),
          for (final a in casa.aparelhos) _aparelho(casa, a),
          const SizedBox(height: 28),
          Botao3D(
            rotulo: 'Salvar cena',
            largura: double.infinity,
            raio: 22,
            cor: Cores.luz,
            aoTocar: _nome.text.trim().isEmpty || _passos.isEmpty ? null : _salvar,
            child: Text(
              'Salvar',
              style: letra(18, peso: 700, cor: _nome.text.trim().isEmpty || _passos.isEmpty ? Cores.texto : const Color(0xFF2B1D05)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _aparelho(Casa casa, Aparelho a) {
    final p = _passos[a.id];
    void muda(Passo? novo) => setState(() => novo == null ? _passos.remove(a.id) : _passos[a.id] = novo);
    Passo com({int? volume, String? app, int? alvo, String? modo}) => Passo(
      a.id,
      ligar: true,
      volume: volume ?? p?.volume,
      app: app == null ? p?.app : (app.isEmpty ? null : app),
      alvo: alvo ?? p?.alvo,
      modo: modo ?? p?.modo,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a.nome, style: letra(18, peso: 620)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Deixar')),
                ButtonSegment(value: 1, label: Text('Ligar')),
                ButtonSegment(value: 2, label: Text('Desligar')),
              ],
              selected: {p == null ? 0 : (p.ligar ? 1 : 2)},
              onSelectionChanged: (s) => muda(switch (s.first) {
                0 => null,
                1 => a.ehAr ? Passo(a.id, ligar: true, alvo: 23, modo: ModoAr.frio.codigo) : Passo(a.id, ligar: true),
                _ => Passo(a.id, ligar: false),
              }),
            ),
          ),
          if (p != null && p.ligar && a.ehAr) ...[
            Row(
              children: [
                Text('${p.alvo ?? 23}°', style: letra(20, peso: 620)),
                Expanded(
                  child: Slider(
                    min: ControleAr.minimo.toDouble(),
                    max: ControleAr.maximo.toDouble(),
                    divisions: ControleAr.maximo - ControleAr.minimo,
                    label: '${p.alvo ?? 23}°',
                    value: (p.alvo ?? 23).toDouble(),
                    onChanged: (v) => muda(com(alvo: v.round())),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final m in ModoAr.values.where((m) => m != ModoAr.quente || a.esquenta || p.modo == m.codigo))
                  ChoiceChip(
                    label: Text(m.nome),
                    selected: p.modo == m.codigo,
                    onSelected: (_) => muda(com(modo: m.codigo)),
                  ),
              ],
            ),
          ],
          if (p != null && p.ligar && !a.ehAr) ...[
            if (casa.tv(a).volumeExato)
              Row(
                children: [
                  Text(p.volume == null ? 'Volume igual' : 'Volume ${p.volume}', style: letra(16)),
                  Expanded(
                    child: Slider(
                      max: 60,
                      divisions: 60,
                      label: '${p.volume ?? 0}',
                      value: (p.volume ?? 0).clamp(0, 60).toDouble(),
                      onChanged: (v) => muda(com(volume: v.round())),
                    ),
                  ),
                ],
              ),
            if (casa.tv(a).apps.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: casa.tv(a).apps.any((x) => x.id == p.app) ? p.app : '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Abrir app'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Nenhum')),
                  for (final x in casa.tv(a).apps)
                    DropdownMenuItem(
                      value: x.id,
                      child: Text(x.nome, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => muda(com(app: v ?? '')),
              ),
          ],
        ],
      ),
    );
  }
}
