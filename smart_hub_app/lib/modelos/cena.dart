/// O que uma cena faz com um aparelho.
class Passo {
  const Passo(this.aparelho, {required this.ligar, this.volume, this.app, this.alvo, this.modo});
  final String aparelho;
  final bool ligar;
  final int? volume;
  final String? app;
  final int? alvo;
  final String? modo;

  factory Passo.deJson(Map<String, dynamic> j) => Passo(
    j['aparelho'] as String,
    ligar: j['ligar'] as bool,
    volume: j['volume'] as int?,
    app: j['app'] as String?,
    alvo: j['alvo'] as int?,
    modo: j['modo'] as String?,
  );

  Map<String, dynamic> paraJson() => {'aparelho': aparelho, 'ligar': ligar, 'volume': ?volume, 'app': ?app, 'alvo': ?alvo, 'modo': ?modo};
}

class Cena {
  const Cena({required this.id, required this.nome, required this.passos});
  final String id;
  final String nome;
  final List<Passo> passos;

  factory Cena.deJson(Map<String, dynamic> j) => Cena(
    id: j['id'] as String,
    nome: j['nome'] as String,
    passos: [for (final p in j['passos'] as List) Passo.deJson((p as Map).cast<String, dynamic>())],
  );

  Map<String, dynamic> paraJson() => {
    'id': id,
    'nome': nome,
    'passos': [for (final p in passos) p.paraJson()],
  };
}
