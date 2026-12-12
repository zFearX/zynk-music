<p align="center">
  <img src="assets/icon/zynk_icon.png" alt="Zynk Music Logo" width="128" height="128" />
</p>

<h1 align="center">Zynk Music</h1>

<p align="center">
  <strong>Sua música, seus amigos e seu visual em um só software.</strong><br />
  Player multiplataforma em Flutter (Windows &amp; Android) combinando a organização de biblioteca do Spotify com a descoberta rápida do YouTube Music.
</p>

<p align="center">
  <a href="https://zynk-music.onrender.com">
    <img src="https://img.shields.io/badge/Site%20Oficial-zynk--music.onrender.com-00E5FF?style=for-the-badge&logo=googlechrome&logoColor=black" alt="Site Oficial" />
  </a>
  <a href="https://github.com/zFearX/zynk-music/releases/latest">
    <img src="https://img.shields.io/github/v/release/zFearX/zynk-music?label=Download&color=9D6BFF&style=for-the-badge" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/Flutter-3.50+-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Windows-x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows" />
  <img src="https://img.shields.io/badge/Android-APK-3DDC84?style=for-the-badge&logo=android&logoColor=black" alt="Android" />
</p>

<p align="center">
  <a href="https://zynk-music.onrender.com"><strong>Site Oficial</strong></a> &nbsp;•&nbsp;
  <a href="https://zynk-music.onrender.com/#baixar"><strong>Baixar (PC &amp; Android)</strong></a> &nbsp;•&nbsp;
  <a href="https://zynk-music.onrender.com/#patch-notes"><strong>Patch Notes</strong></a> &nbsp;•&nbsp;
  <a href="https://zynk-music.onrender.com/privacy"><strong>Privacidade</strong></a>
</p>

---

## Baixar (Windows &amp; Android)

1. Acesse o **[Site Oficial do Zynk Music](https://zynk-music.onrender.com/#baixar)** (ou a aba **[Releases](https://github.com/zFearX/zynk-music/releases/latest)**).
2. Baixe o instalador **`ZynkMusic-Setup-vX.X.X.exe`** para Windows (ou o `.apk` para Android).
3. Execute o instalador *(na primeira vez, se o Windows SmartScreen avisar que o app é novo, clique em **Mais informações → Executar assim mesmo**)*.
4. Atualizações futuras aparecem automaticamente dentro do app com **[Patch Notes](https://zynk-music.onrender.com/#patch-notes)** e download em 1 clique — suas playlists, curtidas e login permanecem salvos.

---

## Principais Recursos

- **Descoberta & Busca Instantânea:** busca ao vivo enquanto digita, histórico visual de artistas/bandas com fotos HD, artistas em alta e sugestões inteligentes.
- **Perfis de Artistas & Seguir:** página dedicada estilo Spotify com banner HD, cor ambiente dinâmica, **Populares**, **Discografia**, **Artistas parecidos** e botão **Seguir / Seguindo**.
- **Letras Sincronizadas (Estilo Karaoke):** varredura luminosa suave linha por linha (50fps), auto-scroll preciso no verso atual e clique em qualquer linha para pular na música.
- **Zynk Jam (Ouvir Juntos):** crie ou entre em salas (`ZYNK-XXXX`) sincronizadas em tempo real com amigos, com fotos de perfil, presença ao vivo e fila colaborativa.
- **Discord Rich Presence:** exibe automaticamente **"Ouvindo Zynk Music"** no seu perfil do Discord no Windows com capa da música, artista e barra de tempo ao vivo.
- **Playlists & Áudio Local:** importe playlists do YouTube por link ou lista de texto, edite nome e capa personalizada, reordene faixas por arraste e importe arquivos locais (`MP3`, `FLAC`, `M4A`, `WAV`, `OGG`, `AAC`).
- **10 Temas Profissionais:** *Zynk Obsidian*, *Spotify Carbon*, *Apple Midnight*, *Velvet Amethyst*, *Sunset Amber*, *Oceanic Teal*, *Rose Quartz*, *Nord Frost*, *AMOLED Pure* e *Porcelain Light* + cor de destaque personalizada e cor dinâmica da capa.
- **Recap & Modo Stories:** estatísticas reais do que você mais ouviu (Semana, Mês, Ano e Tudo) com apresentação interativa estilo Stories.
- **Conta Google & Sincronização na Nuvem:** login oficial com Google OAuth 2.0, perfil editável (nome e foto) e backup/restauração da biblioteca em 1 clique.
- **Experiência Desktop Nativa:** menus de botão direito em todo o app, fila com *Play Next*, Auto-Play contínuo (Rádio) e mini-player redimensionável.

---

## Arquitetura

```text
zynk_music/
├── lib/                 # Aplicativo Flutter (Riverpod, GoRouter, SQLite, media_kit)
│   ├── app/             # Rotas, tema e engine de presets
│   ├── core/            # Banco SQLite, modelos e widgets reutilizáveis
│   ├── features/        # Auth, Home, Search, Artist, Library, Player, Jam, Recap, Settings
│   └── services/        # Audio engine, Backend API, Cloud Sync e Discord Rich Presence
├── backend/             # API Node.js (zero dependências externas) + render.yaml
├── scripts/             # Build automatizado de release (.exe / Inno Setup / .apk)
├── assets/              # Ícone oficial do Zynk Music
├── windows/             # Runner nativo Windows x64
└── android/             # Configuração Android
```

---

## Rodando em Desenvolvimento

### Pré-requisitos
- **Flutter SDK** 3.50+ (Windows / Android)
- **Node.js** 18+ (para o backend)

### 1. Configurar e iniciar o Backend
```bash
cd backend
cp .env.example .env
# Preencha suas chaves em backend/.env (nunca versione o .env)
node server.mjs
```

### 2. Rodar o App Flutter (Windows)
```bash
flutter pub get
flutter run -d windows
```

### 3. Gerar Instalador de Release (Windows / Android)
```powershell
powershell -ExecutionPolicy Bypass -File scripts/build_release.ps1 `
  -BackendUrl "https://sua-url-backend.onrender.com" `
  -Version "1.1.0"
```

---

## Privacidade & Segurança

- Nenhuma chave de API ou credencial sensível é armazenada no código-fonte ou no repositório.
- O login com Google solicita apenas os escopos básicos (`openid`, `email`, `profile`).
- Política de Privacidade disponível em `/privacy` no servidor do aplicativo.

---

<p align="center">
  Feito por <strong>Victor (zFearX)</strong> • Zynk Music
</p>
