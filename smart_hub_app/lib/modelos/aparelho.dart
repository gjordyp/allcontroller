enum Marca {
  lg('LG'),
  samsung('Samsung'),
  roku('Roku'),
  tuya('Tuya');

  const Marca(this.nome);
  final String nome;
}

/// Um aparelho guardado. O [id] não depende do IP, que o roteador troca.
class Aparelho {
  const Aparelho({
    required this.id,
    required this.nome,
    required this.marca,
    required this.ip,
    this.mac,
    this.modelo,
    this.casa = 'Minha casa',
    this.versaoTuya,
    this.googleId,
    this.esquenta = false,
  });

  final String id;
  final String nome;
  final Marca marca;
  final String ip;
  final String? mac;
  final String? modelo;
  final String casa;
  final String? versaoTuya;

  /// Id do aparelho no Google Home, quando ele é comandado por lá.
  final String? googleId;

  /// Ar-condicionado quente e frio.
  final bool esquenta;

  bool get ehAr => marca == Marca.tuya;

  Aparelho copia({String? nome, String? ip, String? mac, String? modelo, String? casa, String? googleId, bool? esquenta}) => Aparelho(
    id: id,
    nome: nome ?? this.nome,
    marca: marca,
    ip: ip ?? this.ip,
    mac: mac ?? this.mac,
    modelo: modelo ?? this.modelo,
    casa: casa ?? this.casa,
    versaoTuya: versaoTuya,
    googleId: googleId ?? this.googleId,
    esquenta: esquenta ?? this.esquenta,
  );

  Map<String, dynamic> paraJson() => {
    'id': id,
    'nome': nome,
    'marca': marca.name,
    'ip': ip,
    'mac': ?mac,
    'modelo': ?modelo,
    'casa': casa,
    'versaoTuya': ?versaoTuya,
    'googleId': ?googleId,
    if (esquenta) 'esquenta': true,
  };

  factory Aparelho.deJson(Map<String, dynamic> j) => Aparelho(
    id: j['id'] as String,
    nome: j['nome'] as String,
    marca: Marca.values.byName(j['marca'] as String),
    ip: j['ip'] as String,
    mac: j['mac'] as String?,
    modelo: j['modelo'] as String?,
    casa: j['casa'] as String? ?? 'Minha casa',
    versaoTuya: j['versaoTuya'] as String?,
    googleId: j['googleId'] as String?,
    esquenta: j['esquenta'] as bool? ?? false,
  );
}
