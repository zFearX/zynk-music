# Preservacao do download MP3

O proprietario confirmou o download e o salvamento no Android antes da remocao dos controles temporarios de diagnostico. A implementacao tambem contem o fluxo Windows. Preserve essas funcionalidades em tarefas futuras.

`AGENTS.md` e `GEMINI.md` registram essa instrucao para agentes de desenvolvimento. `.zynk/mp3-protected.json` define os arquivos exclusivos da funcionalidade por SHA-256 e os pontos de integracao em arquivos compartilhados. A normalizacao de CRLF/LF permite verificar o mesmo codigo no Windows e no CI.

Execute a partir da raiz:

```powershell
python scripts/mp3_guard.py
python scripts/test_mp3_guard.py
flutter test test/mp3_download_test.dart
node --test backend/mp3-download.test.mjs
```

O workflow `Preserve MP3 implementation` acusa exclusoes, substituicoes e perda dos pontos de integracao. Nao impede escrita local nem torna os arquivos imutaveis. Um programa com as mesmas permissoes pode alterar os arquivos, o manifesto e os workflows. Para impedir merge no GitHub, o administrador precisa exigir o status `mp3-protection` na protecao da branch.

## Compilar a implementacao completa

Use Flutter 3.50.2; para Android, Java 17, Android SDK e CMake 3.22.1. O motor Android e gerado a partir do arquivo de dependencias fixadas; nao remova a preparacao do motor antes do build.

```powershell
flutter pub get --enforce-lockfile
dart run scripts/prepare_android_build.dart
python scripts/prepare_download_tools.py --platform android --output android/app/src/main/res/raw
flutter build apk --release --dart-define=ZYNK_BACKEND_URL=https://zynk-music.onrender.com
```

No Windows, o aplicativo precisa dos executaveis empacotados ao lado dele:

```powershell
flutter build windows --release --dart-define=ZYNK_BACKEND_URL=https://zynk-music.onrender.com
python scripts/prepare_download_tools.py --platform windows --output build/windows/x64/runner/Release/tools
```

Nao regrave o manifesto automaticamente. Quando o proprietario solicitar uma mudanca na funcionalidade, revise o diff, execute os testes relevantes e atualize somente os hashes dos arquivos autorizados. Preserve as ancoras de integracao, testes, dependencias fixadas, regras R8, bibliotecas nativas e o fluxo de musica completa; previas de catalogo nao podem substituir o audio completo.

As copias de seguranca locais ficam fora do repositorio e nao devem ser adicionadas ao Git. O restaurador local extrai uma copia verificada para uma pasta nova, preservando o trabalho posterior no projeto atual.
