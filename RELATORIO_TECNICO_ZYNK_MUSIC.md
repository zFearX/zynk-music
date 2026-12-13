# Relatório Técnico Completo — Zynk Music (v1.1.1+5)

> Documento de arquitetura e handoff completo para onboarding de outra IA ou desenvolvedor. Contém o inventário real de todos os arquivos do projeto, fluxo interno de reprodução, API do backend, persistência local/nuvem, integrações nativas Windows/Android e decisões técnicas críticas. *(Nenhuma chave secreta ou credencial é exposta neste documento.)*

---

## 1. Visão Geral & Stack Tecnológica

- **Nome:** Zynk Music (`v1.1.1`, build `5`)
- **Plataformas:** Windows Desktop (`.exe` + instalador Inno Setup `.exe`) e Android (`.apk`), além de site oficial servido pelo próprio backend.
- **Repositório GitHub:** `https://github.com/zFearX/zynk-music` (`branch: main`)
- **Servidor 24/7 + Site Oficial:** `https://zynk-music.onrender.com` (Render.com — deploy automático a cada `git push origin main`).
- **Frontend Mobile/Desktop:** Flutter `3.50.2` / Dart SDK `^3.14.2`
  - UI Kit: `package:material_ui/material_ui.dart` (`material_ui: ^1.1.0`) — **não usar** `package:flutter/material.dart` (depreciado nesta versão do SDK).
  - Estado: `flutter_riverpod: ^3.5.0` (API moderna `Notifier` / `NotifierProvider`, com `listenSelf(...)` como método do `Notifier`).
  - Navegação: `go_router: ^18.1.5` (`ShellRoute` persistente para manter o player e WebView vivos entre telas).
  - Banco local: `sqflite` + `sqflite_common_ffi` (SQLite v4 em `zynk_music_v1.db`) + `shared_preferences`.
  - Áudio nativo: `media_kit: ^1.2.6` + `media_kit_libs_audio: ^1.0.7` (arquivos locais MP3/FLAC/WAV/M4A e fallback de prévia oficial 30s).
  - Player YouTube oficial: `flutter_inappwebview: ^6.1.5` (WebView2 no Windows, Android WebView no Android) rodando o **YouTube IFrame Player API** oficial servido pelo backend (`/embed/youtube/:videoId`).
- **Backend:** Node.js puro (`backend/server.mjs`, **zero dependências npm**, apenas módulos nativos `http`, `fs`, `path`, `crypto`, `url`).
- **Site Oficial:** HTML5 / CSS3 / JS Vanilla (`website/index.html`, `website/styles.css`, `website/app.js`) servido diretamente pelo `backend/server.mjs` em `/`.

---

## 2. Como Tudo Roda Por Trás dos Panos (Subsistemas Críticos)

### 2.1 Motor de Reprodução Híbrido (`PlayerController` + `YouTubeEmbedDock` + `ZynkAudioEngine`)
1. **Arquivos Locais (`MusicSource.local`):** tocados 100% offline via `media_kit` (`ZynkAudioEngine`), sem passar pelo YouTube.
2. **Faixas Online (Catálogo Deezer / Artistas / Playlists / Busca):**
   - `PlayerController.playTrack()` chama `GET /api/resolve-youtube?artist=...&title=...&album=...&durationMs=...`.
   - O backend retorna **até 12 `videoIds` candidatos verificados** (em ordem de melhor score).
   - O `YouTubeEmbedDock` injeta a lista via `window.zynkLoadCandidates(ids, generation)` na página oficial `/embed/youtube/:id` (evitando recarregar o WebView inteiro a cada faixa).
   - **Auto-failover no IFrame:** se um vídeo oficial retornar erro de gravadora (`101` ou `150`), o JS do embed reporta `/api/report-blocked` (somente para `101`/`150`, nunca para `153`/`100`) e **pula instantaneamente** para o próximo candidato da lista de 12.
   - **Fallback extremo:** apenas se todos os candidatos falharem, `PlayerController._fallbackToOfficialStudioPreview()` busca `/api/preview` (MP3 oficial de 30s do Deezer) e toca via `media_kit`.
   - **Prefetch:** após iniciar uma faixa, `_prefetchNextTrack()` já resolve em background a próxima música da fila para troca com latência 0ms.
   - **Proteção contra skip fantasma:** todo comando carrega um inteiro monotônico `playbackGeneration`; estados antigos (`ENDED`) de vídeos anteriores são ignorados.

### 2.2 Motor de Busca & Matching Exato do YouTube (`backend/server.mjs`)
- **Zero-Quota Search (`searchYouTubeWeb`):** consulta a página pública de busca do YouTube (`hl=pt&gl=BR`, `Cookie: SOCS=CAI`) extraindo `ytInitialData` (`videoId`, `title`, `channel`, `durationMs`, `viewCount`, `thumbnail`), eliminando completamente o gargalo de 100 buscas/dia (`HTTP 429`) da API `search.list`. A `search.list` oficial fica apenas como reserva automática.
- **Verificação de Embed (`fetchYouTubeVideoDetails`):** chama `videos.list` (custo de apenas 1 unidade de cota / até 10.000 chamadas = 500.000 vídeos/dia) para validar `status.embeddable` e `regionRestriction` no Brasil (`BR`), além de obter `statistics.viewCount` exato.
- **Busca Paralela de Backups:** `resolveYouTubeCandidates` dispara em paralelo `"${artist} ${cleanTitle}"` + `"${artist} ${cleanTitle} letra"`, garantindo canais oficiais no topo e uploads completos de letra logo atrás como backup caso a gravadora bloqueie o clipe oficial com Erro 150.
- **4 Travas Duras + Pontuação:**
  1. **Trava 1 (Título):** >= 80% das palavras distintivas (ignorando stop-words como `de/do/com`).
  2. **Trava 2 (Duração):** bloqueia YouTube Shorts (`< 75s`) e DVDs/álbuns completos (`> 2.2x` a duração).
  3. **Trava 3 (Sequências — `extractSequelNumbers`):** impede que `Resenha do Arrocha` toque `3.0` ou que `Let's Go 4` toque `Let's Go 3`, sem quebrar títulos iniciados por número (`3 Dias Virado`) nem artistas com número.
  4. **Trava 4 (Artista):** impede que uma música famosa de outro artista com o mesmo título sequestre o player.
  5. **Anti-alterações (word-boundary `-48` pts):** penaliza `speed up`, `sped up`, `slowed`, `reverb`, `grave`, `estourado`, `bass boosted`, `remix`, `cover`, `karaoke`, `mashup`, `nightcore`, `medley`, `1 hora`, etc., usando limites de palavra para não gerar falso positivo (ex: `Graveto` não dispara `grave`).
  6. **Popularidade + Canal Oficial:** `viewCount` (+6 a +28 pts; <2500 views recebe -14 pts) + canal do artista (+24 pts, +10 VEVO/Topic) + tolerância de até 75s extras para intro/outro de clipe oficial.
- **Cache unificado:** chave `${normArtist}::${normCleanTitle}` persistida em `resolveCache` por 7 dias.

### 2.3 Letras Sincronizadas & Karaokê (`lyrics_view.dart` + `/api/lyrics`)
- Backend busca na **LRCLIB** (com fallback por limpeza de sufixos como `- Ao Vivo` / `(feat. ...)`).
- Relógio monotônico local a **50fps** com correção suave de deriva sobre o polling de 600ms do YouTube (impede a luz do karaokê de voltar para trás).
- Auto-scroll exato por `GlobalKey` + `Scrollable.ensureVisible(alignment: 0.34)`, pausando 4s quando o usuário rola manualmente.
- `_KaraokeGlowLine` usa `TextPainter.computeLineMetrics()` para fatiar versos longos e iluminar estritamente **1 linha visual por vez**.

### 2.4 Zynk Jam — Ouvir Junto (`jam_controller.dart` + `/api/jam/*`)
- Salas identificadas por código (`ZYNK-XXXX`) mantidas em `jamRooms` no backend.
- **Presença Real com Fotos:** cada membro envia `memberId`, `userName` e `photoUrl` (suporta URL HTTPS ou avatar base64 data-URI editado). Membros sem heartbeat há `> 12s` (`JAM_MEMBER_TIMEOUT_MS`) são removidos automaticamente; se o anfitrião cair, o próximo membro é promovido automaticamente.
- **Sincronização Livre de Clock Skew:** `serializeJamRoom()` extrapola `livePositionMs` usando **exclusivamente o relógio do servidor** e envia `stateTimestampMs: null` (garantindo retrocompatibilidade com v1.1.0 sem loop de volta de música). O backend também ignora glitches de `positionMs === 0` durante buffering do host, e o cliente usa cooldown de `7s` entre seeks e tolerância de `6,5s`.

### 2.5 Autenticação Google OAuth 2.0 & Backup na Nuvem
- Fluxo nativo Desktop/Mobile via polling: `POST /api/auth/google/start` abre o navegador do usuário no Google → callback em `GET /api/auth/google/callback` → app confirma em `GET /api/auth/google/poll/:state`.
- Perfil editável (`edit_profile_dialog.dart`): permite alterar nome e foto mesmo logado com Gmail (redimensiona a foto local para 200px PNG data-URI para sincronizar na nuvem e aparecer na Zynk Jam).
- Backup automático (`cloud_sync_service.dart` → `/api/sync/backup` & `/api/sync/restore`): salva playlists, músicas curtidas, histórico e artistas seguidos vinculados ao ID da conta Google (suporta Supabase opcional via `backend/supabase_schema.sql` ou armazenamento local em `backups.json`).

### 2.6 Recursos Nativos Windows (C++ & FFI)
- **Bandeja do Sistema (`windows/runner/flutter_window.h` / `.cpp`):**
  - Intercepta `WM_CLOSE` (clicar no `X` ou `Alt+F4`), oculta a janela (`SW_HIDE`) mantendo música + WebView2 + Discord RPC rodando normalmente, e exibe notificação única em UTF-16 (`\u00E3` / `\u00ED`).
  - Clique esquerdo/duplo no ícone da bandeja restaura a janela; clique direito abre menu nativo (**Abrir Zynk Music** / **Sair do Zynk Music**).
  - Trata `TaskbarCreated` (reinício do Explorer) e `WM_QUERYENDSESSION`/`WM_ENDSESSION` (desligamento do Windows).
- **Instância Única + Saída Limpa (`windows/runner/main.cpp`):**
  - Mutex `Local\ZynkMusicSingleInstanceMutex` impede duas instâncias: abrir o atalho novamente envia `WM_APP + 102` para restaurar a janela da bandeja.
  - Encerramento final chama `::TerminateProcess(::GetCurrentProcess(), EXIT_SUCCESS)` após o loop `GetMessage`, evitando crash `Exceção Rápida de Falha` (`__fastfail`) de destrutores COM do WebView2/libmpv após `CoUninitialize`.
- **WebView2 Enxuto (`lib/main.dart`):** inicia `WebViewEnvironment` com `--autoplay-policy=no-user-gesture-required --disable-extensions --disable-background-networking --disable-sync --no-first-run`.
- **Discord Rich Presence (`lib/services/discord/discord_rpc_service.dart`):** implementação pura em `dart:ffi` usando Win32 Named Pipe (`\\.\pipe\discord-ipc-0`), sem DLL externa, exibindo **"Ouvindo Zynk Music"** (`type: 2`) com capa da faixa e barra de progresso ao vivo.

### 2.7 Auto-Updater In-App & Site Oficial
- `GET /api/app-version` lê automaticamente `https://api.github.com/repos/zFearX/zynk-music/releases/latest` (cache de 5 min), identifica `.exe` (Windows) e `.apk` (Android) e retorna versão + Patch Notes.
- `UpdateDialog` (`lib/core/widgets/update_dialog.dart`) compara semver com `kCurrentAppVersion` (`1.1.1`) / `kCurrentAppBuild` (`5`) ao abrir o app e exibe modal de atualização com Patch Notes e download em 1 clique.
- `GET /api/releases` alimenta a aba de Patch Notes e os botões de download dinâmicos do site oficial (`website/`).

---

## 3. Banco de Dados Local (SQLite v4 — `zynk_music_v1.db`)

Definido em `lib/core/database/zynk_database.dart` (`sqflite_common_ffi` no Windows, `sqflite` no Android):

| Tabela | Colunas Principais | Finalidade |
| :--- | :--- | :--- |
| `tracks` | `id`, `title`, `artist`, `album`, `duration_ms`, `source`, `source_uri`, `artwork_url`, `accent_color`, `is_liked`, `added_at` | Biblioteca de faixas locais, curtidas e salvas |
| `playlists` | `id`, `name`, `description`, `cover_color`, `cover_image_path`, `created_at` | Playlists do usuário (com suporte a capa customizada) |
| `playlist_tracks` | `playlist_id`, `track_id`, `position` | Relação N:N ordenada entre playlists e faixas |
| `play_events` | `id`, `track_id`, `title`, `artist`, `source`, `listened_ms`, `played_at`, `hour_of_day`, `weekday` | Histórico de reproduções usado pelo **Zynk Recap** |

---

## 4. Rotas da Aplicação Flutter (`lib/app/router.dart`)

- `/login` → `LoginScreen` (redirecionamento automático quando não autenticado)
- `ShellRoute` (`ZynkShell` — sidebar, top bar com busca/perfil/Jam, `PlayerBar`, `YouTubeEmbedDock`, `QueuePanel`, `NowPlayingScreen` modal):
  - `/home` → `HomeScreen`
  - `/search?q=...` → `SearchScreen`
  - `/library?playlist=...` → `LibraryScreen`
  - `/recap` → `RecapScreen`
  - `/artist/:id` e `/artist?name=...` → `ArtistProfileScreen`
  - `/settings` → `SettingsScreen`

---

## 5. Endpoints da API do Backend (`backend/server.mjs`)

| Método | Rota | Descrição |
| :--- | :--- | :--- |
| `GET` | `/`, `/styles.css`, `/app.js`, `/assets/zynk_icon.png` | Site oficial do Zynk Music |
| `GET` | `/privacy` | Política de privacidade (exigida pelo Google OAuth em produção) |
| `GET` | `/health` | Healthcheck do servidor (versão, tamanho do cache, vídeos bloqueados) |
| `GET` | `/api/app-version` | Última versão publicada no GitHub Releases + URLs `.exe`/`.apk` + Patch Notes |
| `GET` | `/api/releases` | Histórico completo de Releases do GitHub para o site oficial |
| `POST` | `/api/auth/google/start` | Inicia sessão Google OAuth 2.0 e retorna URL de login + `state` |
| `GET` | `/api/auth/google/callback` | Callback oficial do Google OAuth 2.0 |
| `GET` | `/api/auth/google/poll/:state` | Polling do app para receber perfil autenticado |
| `POST` | `/api/sync/backup` | Salva backup na nuvem vinculado ao usuário |
| `GET` | `/api/sync/restore` | Restaura backup na nuvem do usuário |
| `GET` | `/api/search` | Busca unificada (Deezer + YouTube zero-cota + artistas) |
| `GET` | `/api/suggest` | Autocomplete rápido de músicas e artistas |
| `GET` | `/api/trending` | Músicas em alta (Deezer Chart) |
| `GET` | `/api/featured-artists` | Artistas em destaque para a tela de Busca |
| `GET` | `/api/artist/:id` e `/api/artist-by-name` | Perfil completo do artista (banner HD, fãs, top 15 faixas, discografia, relacionados) |
| `GET` | `/api/radio` | Autoplay / Rádio inteligente baseada no artista e relacionados |
| `GET` | `/api/resolve-youtube` | Resolve até 12 `videoIds` verificados (4 travas + zero-cota + `letra` paralelo) |
| `GET` | `/embed/youtube/:videoId` | Página HTML oficial do YouTube IFrame Player com failover automático |
| `GET` | `/api/report-blocked` | Registra `videoId` bloqueado por gravadora (somente códigos `101` e `150`) |
| `GET` | `/api/preview` | Obtém URL fresca de prévia oficial 30s (Deezer) como último fallback |
| `GET` | `/api/lyrics` | Busca letras sincronizadas LRC / texto puro via LRCLIB |
| `POST` | `/api/jam/create` | Cria sala Zynk Jam (`ZYNK-XXXX`) |
| `GET/POST` | `/api/jam/:code` (`join`, `sync`, `state`, `queue`, `leave`) | Sincronização ao vivo, fila compartilhada e presença com timeout de 12s |
| `GET` | `/api/import-playlist` | Importa playlist pública do YouTube por URL/ID |
| `POST` | `/api/import-text-list` | Importa lista de músicas em texto (`Artista - Música`) resolvendo no catálogo |

---

## 6. Inventário Completo de Arquivos do Projeto

### Raiz & Documentação
- `README.md` — Documentação pública do repositório GitHub.
- `pubspec.yaml` / `pubspec.lock` — Manifesto Flutter (`v1.1.1+5`) e dependências travadas.
- `analysis_options.yaml` — Regras do linter (`flutter_lints`).
- `.gitignore`, `.metadata`, `.flutter-plugins-dependencies`, `zynk_music.iml` — Metadados Flutter/Git/IDE.

### App Flutter — Entrada, Tema & Roteamento (`lib/`)
- `lib/main.dart` — Bootstrap do app (`MediaKit.ensureInitialized`, `WebViewEnvironment` enxuto no Windows, `ProviderScope`).
- `lib/app/app.dart` — Widget raiz `ZynkMusicApp` (tema dinâmico + `MaterialApp.router`).
- `lib/app/router.dart` — Definição de todas as rotas `GoRouter` e guard de autenticação.
- `lib/app/theme/theme_presets.dart` — 10 temas visuais pré-configurados (incluindo Obsidian padrão).
- `lib/app/theme/zynk_theme.dart` — `ZynkThemeNotifier` (persistência de tema e `ThemeData`).

### Núcleo Compartilhado (`lib/core/`)
- `lib/core/database/zynk_database.dart` — SQLite singleton v4 (`tracks`, `playlists`, `playlist_tracks`, `play_events`).
- `lib/core/models/music_source.dart` — Enum de fontes (`catalog`, `youtube`, `spotify`, `local`).
- `lib/core/models/track.dart` — Modelo imutável `Track` com serialização SQLite/JSON.
- `lib/core/models/playlist.dart` — Modelo `Playlist` (com suporte a cor e imagem de capa).
- `lib/core/models/play_event.dart` — Modelo `PlayEvent` para estatísticas do Recap.
- `lib/core/models/user_profile.dart` — Modelo `UserProfile` (id, nome, email, foto URL/base64, provedor).
- `lib/core/utils/formatters.dart` — Formatação de tempo (`mm:ss`, `hh:mm:ss`) e números.
- `lib/core/widgets/zynk_logo.dart` — Logo circular do Zynk Music.
- `lib/core/widgets/user_avatar.dart` — Avatar universal (HTTPS, base64 data-URI, arquivo local, iniciais).
- `lib/core/widgets/track_artwork.dart` — Capa de música com fallback estilizado.
- `lib/core/widgets/playlist_cover.dart` — Capa de playlist (imagem customizada, mosaico ou gradiente).
- `lib/core/widgets/source_badge.dart` — Badge visual da origem da faixa (`Estúdio`, `YouTube`, `Local`).
- `lib/core/widgets/stage_mic_icon.dart` — Ícone customizado de microfone de palco para alternar Letras.
- `lib/core/widgets/track_action_menu.dart` — Menus de contexto (botão direito `TrackContextMenuRegion` e `PlaylistContextMenuRegion`).
- `lib/core/widgets/update_dialog.dart` — Modal automático de atualização com Patch Notes e botão de download.

### Funcionalidades (`lib/features/`)
- **Shell & Navegação:**
  - `lib/features/shell/presentation/zynk_shell.dart` — Layout principal responsivo (sidebar, topbar com busca, pílula de perfil clicável, indicador da Jam com avatares empilhados, verificação automática de update, dock do YouTube e barra do player).
- **Autenticação & Perfil:**
  - `lib/features/auth/controller/auth_controller.dart` — Estado de login, logout, edição de nome/foto e restauração de backup.
  - `lib/features/auth/data/auth_repository.dart` — Persistência local da sessão e integração com Google OAuth no backend.
  - `lib/features/auth/presentation/login_screen.dart` — Tela de entrada (Google OAuth 2.0 + modo convidado).
  - `lib/features/auth/presentation/edit_profile_dialog.dart` — Modal para editar nome e escolher/redimensionar foto de perfil.
- **Home & Busca:**
  - `lib/features/home/presentation/home_screen.dart` — Tela inicial (em alta, tocadas recentemente, playlists e acesso rápido).
  - `lib/features/search/presentation/search_screen.dart` — Tela de busca completa (buscas recentes com foto de artistas, artistas seguidos, artistas em alta, resultados de músicas/artistas).
  - `lib/features/search/presentation/top_search_bar.dart` — Barra de busca global no topo com sugestões em tempo real.
- **Artistas:**
  - `lib/features/artist/controller/artist_social_controller.dart` — Controle de artistas seguidos e histórico de artistas pesquisados.
  - `lib/features/artist/presentation/artist_profile_screen.dart` — Página de artista estilo Spotify (banner HD, selo verificado, Play/Shuffle/Seguir, Top 15 Populares, Discografia, Os fãs também curtem).
- **Biblioteca & Playlists:**
  - `lib/features/library/controller/library_controller.dart` — CRUD de músicas, curtidas, playlists, importação de arquivos locais e sincronização.
  - `lib/features/library/presentation/library_screen.dart` — Tela da biblioteca e visualização detalhada de playlists (com destaque na faixa tocando no momento).
  - `lib/features/library/presentation/import_playlist_dialog.dart` — Importação de playlists do YouTube ou listas de texto.
- **Player, Fila & Letras:**
  - `lib/features/player/controller/player_controller.dart` — Cérebro do player (fila prioritária `playNextQueue` + `upNextQueue`, shuffle, repeat, autoplay/rádio, resolução YouTube, prefetch, fallback de prévia e sincronização com Discord RPC).
  - `lib/features/player/presentation/player_bar.dart` — Barra inferior fixa de controles (capa, seek, volume, microfone de letras, fila, tela cheia).
  - `lib/features/player/presentation/now_playing_screen.dart` — Tela expandida "Tocando Agora" (arte grande + painel de letras sincronizadas).
  - `lib/features/player/presentation/lyrics_view.dart` — Motor visual de letras sincronizadas com karaokê linha-a-linha a 50fps.
  - `lib/features/player/presentation/queue_panel.dart` — Painel lateral de fila com reordenação e histórico.
  - `lib/features/player/presentation/youtube_embed_dock.dart` — Mini-player flutuante arrastável e redimensionável do YouTube oficial (`InAppWebView`).
- **Zynk Jam:**
  - `lib/features/jam/controller/jam_controller.dart` — Gerenciamento de sala, heartbeat a cada 2,5s, sincronização sem clock skew e fila compartilhada.
  - `lib/features/jam/presentation/jam_dialog.dart` — Modal para criar/entrar em sala Jam, copiar código, ver participantes com avatar e fila da sala.
- **Recap & Configurações:**
  - `lib/features/recap/controller/recap_controller.dart` — Agregação de minutos ouvidos, top músicas/artistas, fontes e períodos do dia.
  - `lib/features/recap/presentation/recap_screen.dart` — Dashboard visual de estatísticas musicais.
  - `lib/features/settings/presentation/settings_screen.dart` — Seleção de temas, conta/perfil, backup na nuvem, verificação manual de atualização e sobre.

### Serviços (`lib/services/`)
- `lib/services/audio/audio_engine.dart` — Wrapper sobre `media_kit` para arquivos locais e prévias MP3.
- `lib/services/discord/discord_rpc_service.dart` — Cliente nativo Discord Rich Presence via `dart:ffi` + Win32 Named Pipe.
- `lib/services/sources/zynk_backend_service.dart` — Cliente HTTP de todos os endpoints do backend + constantes `kCurrentAppVersion` / `kCurrentAppBuild` / `kDefaultZynkBackendUrl`.
- `lib/services/sources/music_source_service.dart` — Abstração auxiliar de fontes de música.
- `lib/services/sources/spotify_auth_service.dart` — Legado/auxiliar de OAuth Spotify (mantido desacoplado após bloqueio 403 da API Spotify sem Premium).
- `lib/services/sync/cloud_sync_service.dart` — Serialização e envio/restauração do backup do usuário na nuvem.

### Backend (`backend/`)
- `backend/server.mjs` — Servidor HTTP completo (~2.860 linhas, zero dependências npm).
- `backend/package.json` — Metadados Node.js (`type: module`, `start: node server.mjs`).
- `backend/render.yaml` — Blueprint de deploy automático no Render.com.
- `backend/.env.example` — Template das variáveis de ambiente suportadas (`YOUTUBE_API_KEY`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `PUBLIC_BASE_URL`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `APP_LATEST_VERSION`, `APP_LATEST_BUILD`).
- `backend/supabase_schema.sql` — Schema opcional para persistir backups no Supabase PostgreSQL.
- *(Arquivos ignorados pelo Git, apenas em runtime local)*: `backend/.env`, `backend/cache.json`, `backend/backups.json`.

### Site Oficial (`website/`)
- `website/index.html` — Landing page oficial (`#visao-geral`, `#baixar` PC/Android, `#patch-notes`, preview interativo de temas).
- `website/styles.css` — Estilização dark moderna responsiva com os temas do Zynk Music.
- `website/app.js` — Consome `/api/releases` ao vivo para preencher botões de download `.exe`/`.apk` e histórico de Patch Notes + alternador de temas.

### Scripts de Build & Empacotamento (`scripts/`)
- `scripts/build_release.ps1` — Pipeline automatizado de build Windows/Android (inclui auto-patch de `proguard-android-optimize.txt` para compatibilidade do `flutter_inappwebview_android 1.1.3` com AGP 9).
- `scripts/zynk_installer.iss` — Script Inno Setup 6 que gera o instalador único `dist/ZynkMusic-Setup-v<versão>.exe` (`PrivilegesRequired=lowest`, sem exigir admin).

### Camada Nativa Windows (`windows/`)
- `windows/runner/flutter_window.h` & `windows/runner/flutter_window.cpp` — Bandeja do sistema nativa (`Shell_NotifyIconW`, `WM_CLOSE` → `SW_HIDE`, menu de contexto Abrir/Sair, notificação UTF-16, `TaskbarCreated`).
- `windows/runner/main.cpp` — Guard de instância única (`Local\ZynkMusicSingleInstanceMutex`) e saída limpa (`TerminateProcess`) contra crash COM/WebView2.
- `windows/runner/win32_window.h` / `.cpp`, `utils.h` / `.cpp`, `resource.h`, `Runner.rc`, `runner.exe.manifest`, `CMakeLists.txt` — Runner Win32 padrão Flutter.
- `windows/runner/resources/app_icon.ico` — Ícone circular multi-resolução (16px a 256px).
- `windows/CMakeLists.txt`, `windows/flutter/*` — Configuração CMake e registrante de plugins gerados.

### Camada Nativa Android (`android/`)
- `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts`, `android/gradle.properties` — Configuração Gradle/AGP 9.
- `android/app/src/main/AndroidManifest.xml` (+ `debug/` e `profile/`) — Permissões (`INTERNET`, etc.) e atividade principal.
- `android/app/src/main/kotlin/com/zynk/zynk_music/MainActivity.kt` — `FlutterActivity` principal.
- `android/app/src/main/res/mipmap-*/ic_launcher.png` — Ícone circular Android em todas as densidades (`mdpi` a `xxxhdpi`).
- `android/app/src/main/res/drawable*/launch_background.xml`, `values*/styles.xml` — Splash screen e tema nativo Android.

### Assets & Testes
- `assets/icon/zynk_icon.png` — Ícone circular oficial em alta resolução.
- `test/widget_test.dart` — Testes unitários (10 presets de tema, `formatDuration`, agregação do `RecapSummary`).

---

## 7. Armadilhas Conhecidas & Regras Importantes para Qualquer IA Trabalhando Neste Repo

1. **Caminho com `&` no Windows:** o diretório físico contém `Projetos & Estudos`, o que quebra CMake/Gradle em scripts `.bat`. **Sempre rode comandos `flutter` / build a partir do junction NTFS** `C:\Users\Victor\dev\zynk_music`.
2. **SDK Flutter 3.50.2:** use `import 'package:material_ui/material_ui.dart';` (não `flutter/material.dart`).
3. **Riverpod 3.5:** use `listenSelf(...)` dentro do `Notifier` (não `ref.listenSelf(...)`).
4. **AGP 9 + `flutter_inappwebview_android 1.1.3`:** o plugin no pub cache referencia `proguard-android.txt` (removido no AGP 9); deve ser trocado por `proguard-android-optimize.txt` (automatizado em `scripts/build_release.ps1`).
5. **MSVC C++ e acentos:** em `windows/runner/*.cpp`, sempre use escapes Unicode (`\u00E3`, `\u00ED`, etc.) dentro de strings `L"..."` para evitar mojibake no Windows.
6. **Build Inno Setup:** passe sempre `/DMyAppVersion=X.Y.Z` ao `ISCC.exe` (sem isso o script usa o fallback `1.0.0`).
7. **Compliance:** o player **nunca** extrai streams brutos do YouTube nem burla anúncios/DRM — toda reprodução online ocorre via **YouTube IFrame Player API oficial** visível na tela.
