# Download MP3

Implementado nos menus de faixa do Windows (botão direito) e Android (opções), incluindo as opções de “Tocando agora”. Escolha **Baixar MP3**, aguarde a preparação e escolha o destino no seletor nativo. Cancelar interrompe a conexão e a conversão; cancelar o seletor não salva o arquivo. Downloads são individuais, com um diálogo por vez. Mantenha o app aberto durante o download.

Arquivos MP3 locais ou de links diretos são copiados. Outros formatos são enviados ao backend para conversão. Faixas YouTube usam seu ID; faixas de catálogo usam o mesmo resolvedor de candidatos do player. Quando a faixa já está tocando, é usado o vídeo ativo. O arquivo é independente do aplicativo e pode ser aberto por outros players.

## Backend

O recurso exige atualizar o servidor e recompilar o aplicativo. O backend antigo responderá 404; instalar apenas o APK/EXE não habilita a conversão.

- Node 22.16.0, yt-dlp 2026.12.12 com extras `default`, FFmpeg/ffprobe (incluídos pelo Dockerfile).
- Flutter/Dart e dependências de cliente permanecem em `pubspec.lock`; é usada a API estática do file_picker 13.5.0 já instalada.
- Em instalação nativa, FFmpeg/ffprobe e yt-dlp devem estar no PATH do processo. Alternativamente configure `FFMPEG_PATH` com o caminho completo do ffmpeg e `YT_DLP_PATH` com o caminho completo do yt-dlp **executável**, sem aspas no valor e sem argumentos extras. O ffprobe deve ficar ao lado do ffmpeg.
- Limite: 32 MB por arquivo; vídeos YouTube até 20 minutos, sem transmissões ao vivo. Conversões com até 180 segundos por processo; dois trabalhos simultâneos no servidor. Arquivos temporários são removidos ao concluir, falhar ou cancelar. Não há retomada após fechar o aplicativo.
- O seletor nativo grava o arquivo no destino escolhido, sem exigir permissão ampla de armazenamento no Android. O cliente mantém até 32 MB em memória para salvar usando o seletor existente.
- Downloads do YouTube dependem da disponibilidade do vídeo e das respostas do serviço. Erros de extração, servidor ocupado e ferramentas ausentes são apresentados no app. Não há fallback para previews curtos ou arquivos com extensão falsa.

### Docker (na raiz do projeto)

```powershell
docker build -f backend/Dockerfile.mp3 -t zynk-music-mp3 .
docker run --rm -p 8787:8787 --env-file backend/.env zynk-music-mp3
```

No Render, o serviço atual usa runtime Node, que não instala FFmpeg. Configure um serviço Docker usando `backend/Dockerfile.mp3`, com contexto na raiz do repositório, e preserve as mesmas variáveis de ambiente. O serviço precisa permitir tráfego de saída para as fontes de áudio. Não foi feito deploy automaticamente.

### Compilar e validar

```powershell
node --test backend/mp3-download.test.mjs
flutter test test/mp3_download_test.dart
flutter analyze
dart run scripts/prepare_android_build.dart
flutter run -d windows --dart-define=ZYNK_BACKEND_URL=http://127.0.0.1:8787
flutter build windows --release --dart-define=ZYNK_BACKEND_URL=https://SEU-BACKEND
flutter build apk --release --dart-define=ZYNK_BACKEND_URL=https://SEU-BACKEND
```

No celular use o endereço HTTPS do backend; `127.0.0.1` aponta para o próprio celular.

### Conferência manual

1. Baixe uma faixa, escolha a pasta e abra o MP3 em outro player; confira duração e áudio.
2. Repita com arquivo WAV local e link direto de áudio, verificando a conversão.
3. Cancele durante a preparação e durante a transferência; confirme que não foi salvo arquivo parcial.
4. Cancele o seletor e confira a mensagem de cancelamento.
5. Repita no Android físico, salvando em Downloads pelo seletor do sistema.

Os testes de backend substituem a execução das ferramentas para verificar contrato HTTP, parâmetros, cancelamento, concorrência e limpeza. Eles não comprovam extração real no YouTube nem funcionamento do seletor em um dispositivo.

## Validação

- Windows Release compilado; bundle completo em `dist/zynk-music-mp3-windows.zip` (34 entradas, incluindo EXE, DLLs e assets).
- Testes: 9 do backend passaram; 5 do cliente passaram; análise Dart dos arquivos alterados sem problemas.
- Backend publicado em `https://zynk-music.onrender.com`. `GET /api/download/status` confirmou FFmpeg e yt-dlp disponíveis.
- Conversão real no Render: WAV sintético de um segundo enviado ao endpoint; resposta HTTP 200, `audio/mpeg`, MP3 de 10.701 bytes com cabeçalho ID3. Arquivo salvo pelo navegador no PC.
- Extração real do YouTube: a fonte respondeu HTTP 429 (Too Many Requests), confirmado no log do yt-dlp. Não há download de faixas YouTube validado neste servidor. O app apresenta o limite da fonte como erro e permite tentar novamente mais tarde.
- A interface da nova versão Windows ainda não foi validada: a versão instalada já estava aberta, e as versões compartilham a guarda de instância única. O app instalado não foi encerrado.
- O build Android local foi bloqueado na conexão para baixar o Gradle. Foi adicionado um workflow GitHub Actions para compilar e disponibilizar um APK de teste, sem criar releases automaticamente.
- O primeiro build limpo detectou uma incompatibilidade do WebView 1.1.3 com AGP 9: referência ao ProGuard legado. `scripts/prepare_android_build.dart` aplica a alteração conhecida nas duas referências do plugin após resolver as dependências e recusa versões/layouts desconhecidos. A mesma correção já existia no cache local; agora está registrada no build.
- O projeto Android atualmente assina builds Release com chave de debug. O APK gerado em CI é para teste; para atualizar uma instalação existente, é necessário usar a mesma chave de assinatura dessa instalação.
- Não foram alterados dados ou configuração do Supabase.

## Estado dos arquivos locais

O cache original do SDK Flutter não permitia escrita. A validação usou `C:\workspace\zynk-toolchain\flutter` com cache próprio e junctions de leitura para os artefatos já instalados. O SDK original foi preservado. O build Windows copiado foi preservado em `build/windows/x64-before-mp3` antes da geração limpa.

A publicação usa o conector GitHub: a conexão Git pelo terminal com `github.com:443` é bloqueada neste ambiente. Somente arquivos do recurso MP3 são publicados. No servidor principal, a integração é aplicada sobre a versão já pública, com apenas import, criação do handler e chamada da rota; outras alterações locais do usuário permanecem fora desses commits.

## Pacotes gerados e última conferência

- Windows: `dist/zynk-music-mp3-windows.zip`, compilado e com os arquivos necessários conferidos.
- Android: `dist/zynk-music-mp3-android.apk`, compilado no GitHub Actions (run 49426152541, commit 9e06eb2b1b1bcc0898876a63176665c64253dded). O build e upload terminaram com sucesso. APK de 85.154.075 bytes; manifesto, assets Flutter, MainActivity e ZynkPlaybackService presentes.
- ZIP Android conferido contra o SHA256 informado pelo GitHub: `80d5b4a72fae715394fbc77225a66398e2ae5eb893eade25a125c4fdd1000674`.
- APK de teste: segue a configuração de assinatura de debug existente no projeto. Atualização de uma instalação existente exige a mesma chave da instalação.
- Não houve teste em celular físico: o ADB não conseguiu iniciar nesta sessão. A interface nativa de download no Windows também permanece sem validação manual.
- Backend ativo no Render: commit 74fec21474de0c29dfc7efeb51b10c2889acd182. Conversão real WAV→MP3 e salvamento pelo navegador verificados; extração YouTube recebeu HTTP 429 da fonte e permanece bloqueada nesse teste.
