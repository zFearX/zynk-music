# Download MP3

## Correção das prévias de 30 segundos

O download anterior copiava qualquer URL HTTP de `sourceUri`, incluindo as prévias de catálogo e Spotify. Agora essas duas fontes passam pelo resolvedor da faixa completa e pelo downloader do dispositivo. O vídeo ativo é reutilizado quando disponível. Se a faixa completa não for localizada, o app informa a falha sem salvar a prévia. Faixas `creator_` preservam a URL do áudio original, seguindo a convenção do player.

Caso relatado: Peaches, Justin Bieber, Android. A consulta real ao backend retornou `cat_1280165222`, álbum Justice, duração de catálogo 198.000 ms e uma URL `cdnt-preview.dzcdn.net`. O resolvedor consultado com esses metadados retornou o vídeo `tQ0yjYUFKAE`. Isso confirma a origem da prévia e a resolução, não a extração nem a duração do MP3 no celular.

Correção publicada no commit `f78f5d7c1c23f4cba926e1e1465be0c9a2d3c1f8`. Onze testes Flutter passaram: quatro novos testes reproduziram a falha antes da alteração e passaram depois; outro confirma que o áudio dos criadores continua direto. Análise Dart sem problemas. O Windows Release recompilou com sucesso. APK Android compilado e enviado com sucesso no run `49437428901`; validação em celular físico ainda pendente.

Build Android corrigido: https://github.com/zFearX/zynk-music/actions/runs/49437428901 . Em Artifacts, baixe `zynk-music-mp3-android`, extraia o ZIP e instale `app-release.apk`. Artefato `16832267078`, ZIP de 192.060.069 bytes, SHA256 informado pelo GitHub `d62663513fb92280d4b8fe2498a68912267fa88a6e8e6bec6e481afeff9d3f50`. O download local desse ZIP não pôde ser concluído nesta sessão: navegador remoto indisponível e transferência pelo terminal falhou. Não foi conferido o hash de uma cópia local desse APK novo.

Escolha **Baixar MP3** no menu da faixa (botão direito no Windows, opções no Android) ou nas opções de Tocando agora. Aguarde a preparação e escolha o destino no seletor nativo. Mantenha o aplicativo aberto. O arquivo salvo pode ser aberto por outros players.

## Correção do HTTP 429

O Render recebeu HTTP 429 do YouTube ao obter a página do vídeo. Testar a API do player diretamente com `youtube:player_skip=webpage` também falhou, com HTTP 403. Esses resultados foram observados nos logs reais do servidor; trocar apenas os parâmetros do extrator não resolveu o bloqueio.

No Windows e Android, o novo cliente executa a extração e a conversão no próprio dispositivo. A requisição do áudio não passa pelo IP compartilhado do Render. O backend continua fornecendo os candidatos para faixas de catálogo e convertendo arquivos locais/links diretos em outros formatos. MP3 local ou direto é copiado. Outras plataformas mantêm o endpoint anterior do servidor.

O download usa o ID da faixa YouTube ou o vídeo ativo do player; faixas de catálogo usam o resolvedor existente. Não coleta cookies do navegador nem usa serviços de conversão externos. O próprio YouTube ainda pode recusar uma conexão ou vídeo: isso é reportado sem salvar um arquivo parcial.

## Componentes e limites

- Flutter 3.50.2 e dependências do `pubspec.lock`.
- yt-dlp 2026.12.12; Windows: QuickJS-NG 0.18.0 e FFmpeg 9.1. Android: library/ffmpeg 0.18.1, com o motor yt-dlp fixado no build.
- URLs oficiais e hashes SHA256 em `scripts/download-tools.lock.json`. `scripts/prepare_download_tools.py` verifica cada arquivo antes de empacotar. Licenças acompanham os componentes.
- Até 32 MB por arquivo, vídeos de até 20 minutos, sem lives; um diálogo por vez e quatro minutos por extração no dispositivo.
- Cancelar interrompe o trabalho. Temporários do download são removidos após sucesso/falha/cancelamento; não há retomada ao fechar o app.
- O seletor do sistema salva no destino escolhido sem permissão ampla de armazenamento Android. O cliente mantém até 32 MB em memória para salvar.
- No Windows, mantenha a pasta `tools` junto do executável. Executável isolado exibe erro de instalação incompleta.

## Build reproduzível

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

Distribua todo o diretório Release do Windows. Não distribua apenas o EXE. Os workflows `.github/workflows/mp3-windows.yml` e `mp3-android.yml` executam esses passos.

O script Android aplica a correção conhecida de duas referências ProGuard no plugin WebView 1.1.3 após resolver as dependências; recusa versões/layouts desconhecidos. O projeto usa assinatura de debug para Release: o APK gerado é para teste. Atualizar uma instalação existente exige a mesma chave dessa instalação. Não desinstale uma versão existente sem preservar seus dados.

## Validação observada

- Commit da implementação nativa: `11f85930d8fe4e4f4f0404294d81f995afc34cf5`.
- Nove testes de backend e seis testes Flutter passaram. O teste do caminho nativo verifica que o cliente não solicita a extração ao Render; esse teste não prova acesso real ao YouTube.
- Windows compilado localmente e no GitHub Actions, run `49432116508`. O CI executou yt-dlp e QuickJS e gerou um MP3 sintético com FFmpeg, inspecionado com ffprobe.
- Android compilado no GitHub Actions, run `49432116493`; APK universal de 192.580.151 bytes, incluindo os motores nativos. ZIP conferido com SHA256 `460f8c726495b4e06e852303c54ed12d39ffffbbcf92523439e01fe6107f7b39`; recurso yt-dlp e bibliotecas nativas presentes. Ainda sem execução em celular físico nesta sessão.
- ZIP Windows de 129.543.132 bytes conferido com SHA256 `14872e81766a4ab20df41e091f186892a480ca03dff6394fde56a36241494279`.
- Conversão no Render já verificada: WAV sintético de um segundo retornou HTTP 200, audio/mpeg e MP3 de 10.701 bytes, salvo no PC. Isso não comprova download de uma faixa YouTube.
- Extração online pelo novo aplicativo permanece pendente de teste real. A versão instalada mantém uma trava de instância única; o controle remoto não conseguiu encerrá-la/iniciar a versão nova. Foi solicitado abrir manualmente a versão de teste.
- Não foram alterados dados ou configurações do Supabase.

## Conferência no dispositivo

1. Abra a versão nova, escolha uma faixa online e selecione Baixar MP3.
2. Salve com um nome novo, abra em outro player e confira duração e áudio.
3. Cancele outro download durante a preparação/transferência e confira a ausência de arquivo parcial.
4. Repita no Android físico usando o seletor do sistema.

## Ambiente local

Os arquivos do projeto ficam em `C:\workspace\zynk_music`. O SDK Flutter original foi preservado; a validação local usa o cache separado em `C:\workspace\zynk-toolchain\flutter`. O build Windows antigo foi preservado em `build/windows/x64-before-mp3`.

A publicação é feita pelo conector GitHub porque o terminal não alcança GitHub:443 neste ambiente. Apenas arquivos do recurso MP3 são publicados; as demais alterações locais do usuário são preservadas. No servidor principal, a integração pública contém somente import, criação do handler e chamada da rota. O Render permanece no runtime Node existente com ferramentas disponíveis; não foi migrado para Docker.
