# Download MP3

Escolha **Baixar MP3** no menu da faixa (bot�o direito no Windows, op��es no Android) ou nas op��es de Tocando agora. Aguarde a prepara��o e escolha o destino no seletor nativo. Mantenha o aplicativo aberto. O arquivo salvo pode ser aberto por outros players.

## Corre��o do HTTP 429

O Render recebeu HTTP 429 do YouTube ao obter a p�gina do v�deo. Testar a API do player diretamente com `youtube:player_skip=webpage` tamb�m falhou, com HTTP 403. Esses resultados foram observados nos logs reais do servidor; trocar apenas os par�metros do extrator n�o resolveu o bloqueio.

No Windows e Android, o novo cliente executa a extra��o e a convers�o no pr�prio dispositivo. A requisi��o do �udio n�o passa pelo IP compartilhado do Render. O backend continua fornecendo os candidatos para faixas de cat�logo e convertendo arquivos locais/links diretos em outros formatos. MP3 local ou direto � copiado. Outras plataformas mant�m o endpoint anterior do servidor.

O download usa o ID da faixa YouTube ou o v�deo ativo do player; faixas de cat�logo usam o resolvedor existente. N�o coleta cookies do navegador nem usa servi�os de convers�o externos. O pr�prio YouTube ainda pode recusar uma conex�o ou v�deo: isso � reportado sem salvar um arquivo parcial.

## Componentes e limites

- Flutter 3.50.2 e depend�ncias do `pubspec.lock`.
- yt-dlp 2026.12.12; Windows: QuickJS-NG 0.18.0 e FFmpeg 9.1. Android: library/ffmpeg 0.18.1, com o motor yt-dlp fixado no build.
- URLs oficiais e hashes SHA256 em `scripts/download-tools.lock.json`. `scripts/prepare_download_tools.py` verifica cada arquivo antes de empacotar. Licen�as acompanham os componentes.
- At� 32 MB por arquivo, v�deos de at� 20 minutos, sem lives; um di�logo por vez e quatro minutos por extra��o no dispositivo.
- Cancelar interrompe o trabalho. Tempor�rios do download s�o removidos ap�s sucesso/falha/cancelamento; n�o h� retomada ao fechar o app.
- O seletor do sistema salva no destino escolhido sem permiss�o ampla de armazenamento Android. O cliente mant�m at� 32 MB em mem�ria para salvar.
- No Windows, mantenha a pasta `tools` junto do execut�vel. Execut�vel isolado exibe erro de instala��o incompleta.

## Build reproduz�vel

Na raiz do projeto, com Python 3 e Flutter 3.50.2 instalados:

```powershell
flutter pub get --enforce-lockfile
node --test backend/mp3-download.test.mjs
flutter test test/mp3_download_test.dart

flutter build windows --release --dart-define=ZYNK_BACKEND_URL=https://zynk-music.onrender.com
python scripts/prepare_download_tools.py --platform windows --output build/windows/x64/runner/Release/tools

dart run scripts/prepare_android_build.dart
python scripts/prepare_download_tools.py --platform android --output android/app/src/main/res/raw
flutter build apk --release --dart-define=ZYNK_BACKEND_URL=https://zynk-music.onrender.com
```

Distribua todo o diret�rio Release do Windows. N�o distribua apenas o EXE. Os workflows `.github/workflows/mp3-windows.yml` e `mp3-android.yml` executam esses passos.

O script Android aplica a corre��o conhecida de duas refer�ncias ProGuard no plugin WebView 1.1.3 ap�s resolver as depend�ncias; recusa vers�es/layouts desconhecidos. O projeto usa assinatura de debug para Release: o APK gerado � para teste. Atualizar uma instala��o existente exige a mesma chave dessa instala��o. N�o desinstale uma vers�o existente sem preservar seus dados.

## Valida��o observada

- Commit da implementa��o nativa: `11f85930d8fe4e4f4f0404294d81f995afc34cf5`.
- Nove testes de backend e seis testes Flutter passaram. O teste do caminho nativo verifica que o cliente n�o solicita a extra��o ao Render; esse teste n�o prova acesso real ao YouTube.
- Windows compilado localmente e no GitHub Actions, run `49432116508`. O CI executou yt-dlp e QuickJS e gerou um MP3 sint�tico com FFmpeg, inspecionado com ffprobe.
- Android compilado no GitHub Actions, run `49432116493`; APK universal de 192.580.151 bytes, incluindo os motores nativos. ZIP conferido com SHA256 `460f8c726495b4e06e852303c54ed12d39ffffbbcf92523439e01fe6107f7b39`; recurso yt-dlp e bibliotecas nativas presentes. Ainda sem execu��o em celular f�sico nesta sess�o.
- ZIP Windows de 129.543.132 bytes conferido com SHA256 `14872e81766a4ab20df41e091f186892a480ca03dff6394fde56a36241494279`.
- Convers�o no Render j� verificada: WAV sint�tico de um segundo retornou HTTP 200, audio/mpeg e MP3 de 10.701 bytes, salvo no PC. Isso n�o comprova download de uma faixa YouTube.
- Extra��o online pelo novo aplicativo permanece pendente de teste real. A vers�o instalada mant�m uma trava de inst�ncia �nica; o controle remoto n�o conseguiu encerr�-la/iniciar a vers�o nova. Foi solicitado abrir manualmente a vers�o de teste.
- N�o foram alterados dados ou configura��es do Supabase.

## Confer�ncia no dispositivo

1. Abra a vers�o nova, escolha uma faixa online e selecione Baixar MP3.
2. Salve com um nome novo, abra em outro player e confira dura��o e �udio.
3. Cancele outro download durante a prepara��o/transfer�ncia e confira a aus�ncia de arquivo parcial.
4. Repita no Android f�sico usando o seletor do sistema.

## Ambiente local

Os arquivos do projeto ficam em `C:\workspace\zynk_music`. O SDK Flutter original foi preservado; a valida��o local usa o cache separado em `C:\workspace\zynk-toolchain\flutter`. O build Windows antigo foi preservado em `build/windows/x64-before-mp3`.

A publica��o � feita pelo conector GitHub porque o terminal n�o alcan�a GitHub:443 neste ambiente. Apenas arquivos do recurso MP3 s�o publicados; as demais altera��es locais do usu�rio s�o preservadas. No servidor principal, a integra��o p�blica cont�m somente import, cria��o do handler e chamada da rota. O Render permanece no runtime Node existente com ferramentas dispon�veis; n�o foi migrado para Docker.