<p align="center"><img src="marca/icone/AllController-512.png" width="112" alt="Ícone do AllController"></p>

# AllController

Um controle só pra casa: TVs e ar-condicionado no mesmo app Android, com cada aparelho em 3D na tela.

<p align="center">
<img src="smart_hub_app/test/fotos/inicio_tv.png" width="230" alt="Tela inicial com a TV da sala">
<img src="smart_hub_app/test/fotos/tv_apps.png" width="230" alt="Apps da TV">
<img src="smart_hub_app/test/fotos/ar.png" width="230" alt="Controle do ar-condicionado">
</p>

*English summary at the end.*

## O que funciona hoje

**É uma versão de testes.** A tabela diz o que já foi provado em aparelho de verdade.

| Aparelho | Como conecta | Situação |
|---|---|---|
| **TV LG** (webOS) | Direto no Wi-Fi, sem conta | Testado em 2 TVs: apps, volume, setas, ponteiro e teclado. Ligar a TV desligada ainda precisa de mais teste |
| **Roku e AOC Roku** | Direto no Wi-Fi | A versão antiga do app foi testada numa AOC; esta ainda não. Na TV, ligue "Controle por apps móveis" |
| **Samsung** (Tizen) | Direto no Wi-Fi | Escrito, sem teste em aparelho |
| **Ar-condicionado pelo Google Home** | Pela sua conta do Google | Testado num ar split: ligar, temperatura, modos e velocidade do vento. **Só pra quem compilar o app** (veja abaixo) |
| **Ar-condicionado Tuya pela chave** | Direto no Wi-Fi | Testado só contra um aparelho simulado. Protocolo Tuya 3.5 não funciona |

Também tem **cenas** (vários comandos num toque) e **timer** do ar, os dois sem prova em aparelho ainda.

**Ainda falta:** Google TV e TCL, usar as TVs de fora de casa, horários, widget, separar por casa, e palheta e turbo do ar.

## Usar
1. Instale o APK que está em [Releases](../../releases). Precisa de Android 10 ou mais novo, de 64 bits.
2. Ligue a TV, com o celular na mesma rede.
3. Toque em **+**, escolha a TV e **aceite o pedido na tela dela**.

As permissões das TVs ficam no cofre do próprio celular. O app não tem servidor nem coleta dados.

### "Desligada", mas a TV está ligada?
Confira se o celular e a TV estão no mesmo Wi-Fi, sem rede de visitante. Um caso curioso que a gente achou, e outros, estão no [diário](docs/DIARIO.md).

## Compilar
Precisa do Flutter, do Android SDK e do **SDK do Google Home**, que o Google não deixa num repositório comum:

1. Baixe o SDK das [Google Home APIs pra Android](https://developers.home.google.com/apis/android/overview) (a gente usa a 1.12.0, pacotes 17.12.0).
2. Descompacte de um jeito que exista `sdk_google_home/repo/com/google/android/gms/...` na raiz deste projeto.
3. Rode:
   ```sh
   cd smart_hub_app
   flutter pub get
   flutter run
   ```

Pro **ar pelo Google Home** funcionar, crie um projeto seu no Google Cloud, com a tela de consentimento e um cliente OAuth de Android com o pacote `com.smarthub.smart_hub_app` e a SHA-1 da **sua** assinatura. No APK pronto essa parte só funciona pra contas de teste do projeto.

## Por dentro
- `lib/controles/`: um arquivo por marca. Marca nova entra seguindo o contrato de `controle_tv.dart`.
- `lib/servicos/`: achar aparelhos na rede, Wake-on-LAN e a ponte com o Google Home.
- `lib/pecas/` e `lib/telas/`: o 3D e as telas.
- `tool/`: provas contra uma TV de verdade.
- [docs/DIARIO.md](docs/DIARIO.md): tudo que a gente aprendeu apanhando dos protocolos.

## Dê seu palpite
Ideia, dúvida ou problema: veja [CONTRIBUTING.md](CONTRIBUTING.md). Ajuda muito dizer **o modelo da sua TV e se funcionou**. Segurança: [SECURITY.md](SECURITY.md).

## Licença
MIT ([LICENSE](LICENSE)). A fonte Archivo é [OFL](smart_hub_app/assets/fontes/OFL.txt). O SDK do Google Home tem licença própria e não está aqui. As marcas citadas são dos seus donos; o projeto não tem ligação com nenhuma delas.

---

**English:** AllController is one Android remote for the home: LG webOS, Roku and Samsung TVs over local Wi-Fi, plus air conditioners through Google Home or a local Tuya key. It is a beta: LG was tested on two real TVs, the others still need testers. The APK in Releases controls TVs; the Google Home part needs your own build and Google Cloud project. The app is in Portuguese; issues and pull requests in English are welcome.
