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

## Validação nesta sessão

- `node --test backend/mp3-download.test.mjs`: 7 testes passaram, incluindo execução real de subprocesso e diagnóstico de executável ausente.
- `node --check` em `backend/server.mjs` e `backend/mp3-download.mjs`: passou.
- Análise Dart dos três arquivos de implementação alterados e do novo teste: sem problemas. Foi necessário redirecionar `LOCALAPPDATA` para uma pasta temporária permitida para o cache do analisador.
- Formatação dos novos arquivos Dart: passou.
- `flutter test test/mp3_download_test.dart --no-pub`: 5 testes passaram após preparar um cache gravável em `C:\workspace\zynk-toolchain\flutter`. Os diretórios de SDK e artefatos originais são reutilizados por junctions para leitura; o SDK original não foi alterado. `APPDATA` e `LOCALAPPDATA` são redirecionados apenas nos processos de validação para `C:\Users\Victor\AppData\Local\Temp\zynk-validation`.
- O build Windows copiado continha caminhos absolutos antigos. Foi preservado em `build/windows/x64-before-mp3` e foi iniciada uma geração limpa em `build/windows/x64`, reutilizando o arquivo libmpv existente após conferir seu MD5 esperado pelo plugin e os pacotes NuGet em cache.
- Build Windows Release concluído com sucesso: `build/windows/x64/runner/Release/zynk_music.exe`. Foi necessário corrigir apenas no cache gerado o destino de instalação para a pasta do bundle, que havia sido inicializado como `C:/Program Files/zynk_music`.
- Bundle Windows empacotado em `dist/zynk-music-mp3-windows.zip`. A tentativa de iniciar a nova versão não validou sua interface: o app instalado já estava aberto, e o runner possui uma guarda de instância única compartilhada entre as versões. O app instalado não foi encerrado.
- Build Android iniciado, mas bloqueado no download do Gradle: `java.net.SocketException: Permission denied: connect`. Não foi gerado um APK novo.
- Render conectado e workspace confirmado pelo usuário. Serviço identificado: `zynk-music`, runtime Node, branch `main`, diretório `backend/`, deploy automático por commit. Nenhuma configuração do serviço foi alterada.
- `git ls-remote origin refs/heads/main`: falhou porque a conexão do terminal com `github.com:443` está indisponível. O conector GitHub foi conectado depois e confirmou acesso de escrita, permitindo preparar a publicação por essa via.
- O primeiro envio de blob pelo conector GitHub foi rejeitado pela revisão automática: publicar código local no repositório público requer autorização explícita para esse destino. Nenhum commit, branch ou PR foi criado; o Render não foi alterado. Publicação aguardando essa autorização.
- FFmpeg não está acessível pelo PATH desta sessão; o yt-dlp instalado também tem execução negada. A conversão real e o seletor nativo no Windows/Android permanecem sem validação. O Dockerfile foi escrito, mas não foi construído (Docker indisponível).

Próximo teste: instalar/ativar as ferramentas no backend, executar os comandos de teste/build acima com acesso de escrita ao SDK e baixar uma faixa no Windows e em Android físico conforme a conferência manual.
