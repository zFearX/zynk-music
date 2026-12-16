/* Zynk Music iOS / Web PWA Client */
(() => {
  const ICONS = {
    play: '<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><polygon points="6 4 20 12 6 20 6 4"/></svg>',
    playLg: '<svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><polygon points="6 4 20 12 6 20 6 4"/></svg>',
    pause: '<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/></svg>',
    pauseLg: '<svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/></svg>',
    heart: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20.84 4.61a5.5 5.5 0 0 0-7.78 0L12 5.67l-1.06-1.06a5.5 5.5 0 0 0-7.78 7.78l1.06 1.06L12 21.23l7.78-7.78 1.06-1.06a5.5 5.5 0 0 0 0-7.78z"/></svg>',
    heartFilled: '<svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20.84 4.61a5.5 5.5 0 0 0-7.78 0L12 5.67l-1.06-1.06a5.5 5.5 0 0 0-7.78 7.78l1.06 1.06L12 21.23l7.78-7.78 1.06-1.06a5.5 5.5 0 0 0 0-7.78z"/></svg>',
    plus: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    minus: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><line x1="8" y1="12" x2="16" y2="12"/></svg>',
    shuffle: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="16 3 21 3 21 8"/><line x1="4" y1="20" x2="21" y2="3"/><polyline points="21 16 21 21 16 21"/><line x1="15" y1="15" x2="21" y2="21"/><line x1="4" y1="4" x2="9" y2="9"/></svg>',
  };

  const STORAGE_KEYS = {
    user: 'zynk_pwa_user_v1',
    guestDismissed: 'zynk_pwa_guest_v1',
    tracks: 'zynk_pwa_tracks_v1',
    playlists: 'zynk_pwa_playlists_v1',
    recent: 'zynk_pwa_recent_v1',
    history: 'zynk_pwa_search_history_v1',
    theme: 'zynk_pwa_theme_v1',
    iosBannerDismissed: 'zynk_pwa_ios_banner_dismissed',
  };

  const state = {
    user: loadJson(STORAGE_KEYS.user, null),
    guestMode: localStorage.getItem(STORAGE_KEYS.guestDismissed) === '1',
    tracks: loadJson(STORAGE_KEYS.tracks, []),
    playlists: loadJson(STORAGE_KEYS.playlists, []),
    recent: loadJson(STORAGE_KEYS.recent, []),
    searchHistory: loadJson(STORAGE_KEYS.history, []),
    trendingTracks: [],
    featuredArtists: [],
    creatorTracks: [],
    currentTrack: null,
    queue: [],
    queueIndex: -1,
    isPlaying: false,
    shuffle: false,
    repeat: false,
    showVideo: false,
    durationSec: 0,
    positionSec: 0,
    playbackMode: 'none', // 'youtube' | 'audio'
    ytReady: false,
    ytPlayer: null,
    ytCandidates: [],
    ytCandidateIdx: 0,
    playGen: 0,
    lyrics: null,
    openPlaylistId: null,
    libTab: 'playlists',
    jam: null,
    jamPollTimer: null,
    syncDebounce: null,
    followingIds: new Set(),
    pendingPlaylistTrack: null,
  };

  const directAudio = document.getElementById('direct-audio');
  const bgKeepAlive = document.getElementById('bg-keepalive');
  let toastTimer = null;
  let silentWavUrl = null;

  // Generate a tiny 1-second silent WAV in memory to keep iOS audio session alive
  function ensureSilentAudioUrl() {
    if (silentWavUrl) return silentWavUrl;
    const sampleRate = 8000;
    const numSamples = sampleRate;
    const buffer = new ArrayBuffer(44 + numSamples * 2);
    const view = new DataView(buffer);
    const writeStr = (off, s) => {
      for (let i = 0; i < s.length; i++) view.setUint8(off + i, s.charCodeAt(i));
    };
    writeStr(0, 'RIFF');
    view.setUint32(4, 36 + numSamples * 2, true);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    view.setUint32(16, 16, true);
    view.setUint16(20, 1, true);
    view.setUint16(22, 1, true);
    view.setUint32(24, sampleRate, true);
    view.setUint32(28, sampleRate * 2, true);
    view.setUint16(32, 2, true);
    view.setUint16(34, 16, true);
    writeStr(36, 'data');
    view.setUint32(40, numSamples * 2, true);
    silentWavUrl = URL.createObjectURL(new Blob([buffer], { type: 'audio/wav' }));
    return silentWavUrl;
  }

  function setBackgroundSessionActive(active) {
    try {
      if (active) {
        if (!bgKeepAlive.src) bgKeepAlive.src = ensureSilentAudioUrl();
        bgKeepAlive.volume = 0.01;
        bgKeepAlive.play().catch(() => {});
      } else {
        bgKeepAlive.pause();
      }
    } catch {}
  }

  function loadJson(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch {
      return fallback;
    }
  }

  function saveJson(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch {}
  }

  function toast(msg) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2800);
  }

  function fmtTime(sec) {
    const s = Math.max(0, Math.floor(sec || 0));
    const m = Math.floor(s / 60);
    const r = s % 60;
    return `${m}:${String(r).padStart(2, '0')}`;
  }

  function esc(str) {
    return String(str || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function artworkFor(track) {
    return (track && track.artworkUrl) ? track.artworkUrl : '/assets/zynk_icon.png';
  }

  function isLiked(trackId) {
    const t = state.tracks.find((x) => x.id === trackId);
    return Boolean(t && t.isLiked);
  }

  // --- LOGIN GATE ---
  function updateAuthGate() {
    const isAuthenticated = Boolean(state.user) || state.guestMode;
    document.getElementById('login-screen').hidden = isAuthenticated;
    document.getElementById('app-shell').hidden = !isAuthenticated;
    const isIos = /iPad|iPhone|iPod/.test(navigator.userAgent) && !window.MSStream;
    const isStandalone = window.navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone)').matches;
    document.getElementById('login-ios-tip').hidden = !(isIos && !isStandalone);
  }

  // --- THEME ---
  function applyTheme(theme) {
    const t = theme || 'obsidian';
    document.documentElement.setAttribute('data-theme', t);
    localStorage.setItem(STORAGE_KEYS.theme, t);
  }
  applyTheme(localStorage.getItem(STORAGE_KEYS.theme) || 'obsidian');

  // --- iOS INSTALL BANNER ---
  function maybeShowIosBanner() {
    const isIos = /iPad|iPhone|iPod/.test(navigator.userAgent) && !window.MSStream;
    const isStandalone = window.navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone)').matches;
    if (isIos && !isStandalone && !localStorage.getItem(STORAGE_KEYS.iosBannerDismissed)) {
      document.getElementById('ios-install-banner').hidden = false;
    }
  }

  // --- SERVICE WORKER ---
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('/app/sw.js').catch(() => {});
  }

  // --- BACKGROUND RESUME HANDLER (iOS Safari) ---
  document.addEventListener('visibilitychange', () => {
    if (!state.currentTrack || !state.isPlaying) return;
    if (document.visibilityState === 'hidden') {
      // Attempt to keep YouTube/audio running immediately if Safari pauses on lock/switch
      setTimeout(() => {
        if (!state.isPlaying) return;
        if (state.playbackMode === 'youtube' && state.ytPlayer && typeof state.ytPlayer.playVideo === 'function') {
          try { state.ytPlayer.playVideo(); } catch {}
        } else if (state.playbackMode === 'audio' && directAudio.paused) {
          directAudio.play().catch(() => {});
        }
      }, 280);
    } else {
      updateMediaSession();
    }
  });

  // --- YOUTUBE IFRAME API (PROPER onReady PROMISE + ORIGIN) ---
  let ytReadyPromise = null;
  let ytReadyResolve = null;

  function createYtPlayerInstance() {
    if (state.ytPlayer || !window.YT || typeof window.YT.Player !== 'function') return;
    state.ytPlayer = new YT.Player('yt-player-mount', {
      height: '100%',
      width: '100%',
      host: 'https://www.youtube.com',
      playerVars: {
        autoplay: 1,
        playsinline: 1,
        controls: 1,
        rel: 0,
        modestbranding: 1,
        enablejsapi: 1,
        origin: window.location.origin,
      },
      events: {
        onReady: () => {
          state.ytReady = true;
          if (ytReadyResolve) {
            ytReadyResolve(state.ytPlayer);
            ytReadyResolve = null;
          }
        },
        onStateChange: (ev) => {
          if (state.playbackMode !== 'youtube') return;
          if (ev.data === YT.PlayerState.PLAYING) {
            state.isPlaying = true;
            setNotice('');
            setBackgroundSessionActive(true);
            updatePlayButtons();
            renderTrendingHome();
            updateMediaSession();
          } else if (ev.data === YT.PlayerState.PAUSED) {
            state.isPlaying = false;
            setBackgroundSessionActive(false);
            updatePlayButtons();
            renderTrendingHome();
            updateMediaSession();
          } else if (ev.data === YT.PlayerState.ENDED) {
            nextTrack(true);
          }
        },
        onError: () => {
          if (state.playbackMode !== 'youtube') return;
          state.ytCandidateIdx += 1;
          if (state.ytCandidateIdx < state.ytCandidates.length) {
            const nextId = state.ytCandidates[state.ytCandidateIdx];
            try {
              state.ytPlayer.loadVideoById(nextId);
              state.ytPlayer.playVideo();
            } catch {}
          } else if (state.currentTrack && state.currentTrack.sourceUri && /^https?:\/\//i.test(state.currentTrack.sourceUri)) {
            startDirectAudio(state.currentTrack.sourceUri, 'Prévia oficial (embed restrito pela gravadora)');
          } else {
            setNotice('Vídeo indisponível — tente outra faixa.');
          }
        },
      },
    });
  }

  window.onYouTubeIframeAPIReady = () => {
    createYtPlayerInstance();
  };

  function waitForYouTubePlayer(timeoutMs = 8000) {
    if (state.ytReady && state.ytPlayer && typeof state.ytPlayer.loadVideoById === 'function') {
      return Promise.resolve(state.ytPlayer);
    }
    if (!ytReadyPromise) {
      ytReadyPromise = new Promise((resolve) => {
        ytReadyResolve = resolve;
        if (window.YT && typeof window.YT.Player === 'function') {
          createYtPlayerInstance();
        }
        setTimeout(() => {
          if (!state.ytReady && ytReadyResolve) {
            ytReadyResolve(null);
            ytReadyResolve = null;
          }
        }, timeoutMs);
      });
    }
    return ytReadyPromise;
  }

  // Trigger immediately if YT API already loaded before app.js ran
  if (window.YT && typeof window.YT.Player === 'function') {
    createYtPlayerInstance();
  }

  // --- DIRECT AUDIO EVENTS ---
  directAudio.addEventListener('play', () => {
    if (state.playbackMode !== 'audio') return;
    state.isPlaying = true;
    updatePlayButtons();
    updateMediaSession();
  });
  directAudio.addEventListener('pause', () => {
    if (state.playbackMode !== 'audio') return;
    state.isPlaying = false;
    updatePlayButtons();
    updateMediaSession();
  });
  directAudio.addEventListener('ended', () => {
    if (state.playbackMode !== 'audio') return;
    nextTrack(true);
  });

  function startDirectAudio(url, notice = '') {
    setBackgroundSessionActive(false);
    if (state.ytPlayer && typeof state.ytPlayer.stopVideo === 'function') {
      try { state.ytPlayer.stopVideo(); } catch {}
    }
    state.playbackMode = 'audio';
    setNotice(notice);
    directAudio.src = url;
    directAudio.play().catch(() => {
      setNotice('Toque em Tocar para iniciar no Safari');
    });
  }

  function extractYtId(uri) {
    if (!uri) return null;
    if (uri.startsWith('youtube:video:')) return uri.replace('youtube:video:', '').trim();
    const m = String(uri).match(/(?:v=|youtu\.be\/|embed\/)([a-zA-Z0-9_-]{11})/);
    return m ? m[1] : null;
  }

  function isDirectCreatorAudio(track) {
    return Boolean(
      track &&
      track.sourceUri &&
      /^https?:\/\//i.test(track.sourceUri) &&
      (String(track.id || '').startsWith('creator_') ||
        track.sourceUri.includes('zynk-creator-audio') ||
        /\.(mp3|m4a|wav|ogg)(\?|$)/i.test(track.sourceUri)),
    );
  }

  async function playTrack(track, queue = null) {
    if (!track) return;
    const gen = ++state.playGen;

    if (Array.isArray(queue) && queue.length > 0) {
      state.queue = [...queue];
      state.queueIndex = state.queue.findIndex((t) => t.id === track.id);
      if (state.queueIndex === -1) {
        state.queue.unshift(track);
        state.queueIndex = 0;
      }
    } else if (!state.queue.some((t) => t.id === track.id)) {
      state.queue = [track];
      state.queueIndex = 0;
    } else {
      state.queueIndex = state.queue.findIndex((t) => t.id === track.id);
    }

    state.currentTrack = track;
    state.positionSec = 0;
    state.durationSec = Math.max(0, (track.durationMs || 0) / 1000);
    saveRecent(track);
    upsertTrackLocal(track);
    renderPlayerUi();
    renderQueue();
    fetchLyricsFor(track);
    if (state.jam && state.jam.isHost) pushJamState();

    // 1. Direct MP3/M4A/WAV (Creator Studio tracks — native iOS background audio!)
    if (isDirectCreatorAudio(track)) {
      startDirectAudio(track.sourceUri, 'Áudio original (segundo plano nativo)');
      return;
    }

    // 2. Direct YouTube or resolve full YouTube audio
    directAudio.pause();
    directAudio.removeAttribute('src');
    setBackgroundSessionActive(true);
    setNotice('Carregando música completa...');

    const directYt = extractYtId(track.sourceUri);
    let candidates = directYt ? [directYt] : [];

    if (candidates.length === 0) {
      try {
        const params = new URLSearchParams({
          title: track.title || '',
          artist: track.artist || '',
          album: track.album || '',
          durationMs: String(track.durationMs || 0),
        });
        const resp = await fetch(`/api/resolve-youtube?${params}`);
        if (gen !== state.playGen) return;
        if (resp.ok) {
          const data = await resp.json();
          if (Array.isArray(data.candidates) && data.candidates.length > 0) {
            candidates = data.candidates;
          } else if (data.videoId) {
            candidates = [data.videoId];
          }
        }
      } catch {}
    }

    if (gen !== state.playGen) return;

    if (candidates.length > 0) {
      const yt = await waitForYouTubePlayer(8000);
      if (gen !== state.playGen) return;
      if (yt && typeof yt.loadVideoById === 'function') {
        state.playbackMode = 'youtube';
        state.ytCandidates = candidates;
        state.ytCandidateIdx = 0;
        setNotice('');
        try {
          yt.loadVideoById(candidates[0]);
          yt.playVideo();
        } catch {}
        state.isPlaying = true;
        updatePlayButtons();
        renderTrendingHome();
        updateMediaSession();
        return;
      }
    }

    if (track.sourceUri && /^https?:\/\//i.test(track.sourceUri)) {
      startDirectAudio(track.sourceUri, 'Prévia oficial');
      return;
    }

    setNotice('Não foi possível reproduzir esta faixa.');
  }

  function togglePlayPause() {
    if (!state.currentTrack) return;
    if (state.playbackMode === 'youtube' && state.ytPlayer) {
      if (state.isPlaying) {
        state.ytPlayer.pauseVideo();
        state.isPlaying = false;
        setBackgroundSessionActive(false);
      } else {
        state.ytPlayer.playVideo();
        state.isPlaying = true;
        setBackgroundSessionActive(true);
      }
      updatePlayButtons();
      updateMediaSession();
    } else if (state.playbackMode === 'audio') {
      if (directAudio.paused) directAudio.play().catch(() => {});
      else directAudio.pause();
    }
    if (state.jam && state.jam.isHost) pushJamState();
  }

  function seekTo(sec) {
    state.positionSec = sec;
    if (state.playbackMode === 'youtube' && state.ytPlayer && typeof state.ytPlayer.seekTo === 'function') {
      state.ytPlayer.seekTo(sec, true);
    } else if (state.playbackMode === 'audio') {
      directAudio.currentTime = sec;
    }
    updateProgressUi();
    updateMediaSession();
    if (state.jam && state.jam.isHost) pushJamState();
  }

  function nextTrack(fromEnd = false) {
    if (state.repeat && fromEnd && state.currentTrack) {
      seekTo(0);
      if (!state.isPlaying) togglePlayPause();
      return;
    }
    if (state.queue.length === 0) return;
    let nextIdx = state.queueIndex + 1;
    if (state.shuffle && state.queue.length > 1) {
      nextIdx = Math.floor(Math.random() * state.queue.length);
    }
    if (nextIdx >= state.queue.length) nextIdx = 0;
    playTrack(state.queue[nextIdx], state.queue);
  }

  function prevTrack() {
    if (state.positionSec > 4) {
      seekTo(0);
      return;
    }
    if (state.queue.length === 0) return;
    const prevIdx = (state.queueIndex - 1 + state.queue.length) % state.queue.length;
    playTrack(state.queue[prevIdx], state.queue);
  }

  function closePlayer() {
    state.playGen += 1;
    setBackgroundSessionActive(false);
    if (state.ytPlayer && typeof state.ytPlayer.stopVideo === 'function') {
      try { state.ytPlayer.stopVideo(); } catch {}
    }
    directAudio.pause();
    directAudio.removeAttribute('src');
    state.currentTrack = null;
    state.isPlaying = false;
    state.playbackMode = 'none';
    document.getElementById('mini-player').hidden = true;
    closeNowSheet();
    renderAllListsHighlight();
    if ('mediaSession' in navigator) {
      try { navigator.mediaSession.playbackState = 'none'; } catch {}
    }
  }

  function setNotice(text) {
    document.getElementById('playback-notice').textContent = text || '';
  }

  function updatePlayButtons() {
    document.getElementById('mini-play-btn').innerHTML = state.isPlaying ? ICONS.pause : ICONS.play;
    document.getElementById('btn-play').innerHTML = state.isPlaying ? ICONS.pauseLg : ICONS.playLg;
  }

  function renderPlayerUi() {
    const t = state.currentTrack;
    if (!t) return;
    document.getElementById('mini-player').hidden = false;
    const art = artworkFor(t);
    document.getElementById('mini-art').src = art;
    document.getElementById('mini-title').textContent = t.title;
    document.getElementById('mini-artist').textContent = t.artist;
    document.getElementById('now-art').src = art;
    document.getElementById('now-title').textContent = t.title;
    document.getElementById('now-artist').textContent = t.artist;
    updateLikeButton();
    updatePlayButtons();
    renderAllListsHighlight();
  }

  function updateLikeButton() {
    const btn = document.getElementById('now-like-btn');
    const liked = state.currentTrack && isLiked(state.currentTrack.id);
    btn.innerHTML = liked ? ICONS.heartFilled : ICONS.heart;
    btn.classList.toggle('is-active', Boolean(liked));
  }

  function updateProgressUi() {
    const dur = Math.max(1, state.durationSec || 1);
    const pos = Math.min(dur, Math.max(0, state.positionSec || 0));
    const pct = (pos / dur) * 100;
    document.getElementById('mini-progress-fill').style.width = `${pct}%`;
    document.getElementById('seek-slider').value = String(Math.round(pct * 10));
    document.getElementById('time-current').textContent = fmtTime(pos);
    document.getElementById('time-total').textContent = fmtTime(state.durationSec);
    highlightActiveLyric(pos * 1000);
  }

  function updateMediaSession() {
    if (!('mediaSession' in navigator) || !state.currentTrack) return;
    const t = state.currentTrack;
    try {
      navigator.mediaSession.metadata = new MediaMetadata({
        title: t.title,
        artist: t.artist,
        album: t.album || 'Zynk Music',
        artwork: [{ src: artworkFor(t), sizes: '512x512', type: 'image/png' }],
      });
      navigator.mediaSession.playbackState = state.isPlaying ? 'playing' : 'paused';
      if (state.durationSec > 0 && typeof navigator.mediaSession.setPositionState === 'function') {
        navigator.mediaSession.setPositionState({
          duration: state.durationSec,
          playbackRate: 1.0,
          position: Math.min(state.durationSec, Math.max(0, state.positionSec || 0)),
        });
      }
      navigator.mediaSession.setActionHandler('play', () => { if (!state.isPlaying) togglePlayPause(); });
      navigator.mediaSession.setActionHandler('pause', () => { if (state.isPlaying) togglePlayPause(); });
      navigator.mediaSession.setActionHandler('previoustrack', prevTrack);
      navigator.mediaSession.setActionHandler('nexttrack', () => nextTrack(false));
      navigator.mediaSession.setActionHandler('seekto', (details) => {
        if (typeof details.seekTime === 'number') seekTo(details.seekTime);
      });
    } catch {}
  }

  setInterval(() => {
    if (!state.currentTrack || !state.isPlaying) return;
    if (state.playbackMode === 'youtube' && state.ytPlayer && typeof state.ytPlayer.getCurrentTime === 'function') {
      const p = state.ytPlayer.getCurrentTime() || 0;
      const d = state.ytPlayer.getDuration() || state.durationSec;
      state.positionSec = p;
      if (d > 0) state.durationSec = d;
      updateProgressUi();
    } else if (state.playbackMode === 'audio') {
      state.positionSec = directAudio.currentTime || 0;
      if (directAudio.duration && !Number.isNaN(directAudio.duration)) {
        state.durationSec = directAudio.duration;
      }
      updateProgressUi();
    }
  }, 500);

  // --- LYRICS ---
  async function fetchLyricsFor(track) {
    const box = document.getElementById('lyrics-container');
    state.lyrics = null;
    box.innerHTML = '<div class="empty-card">Buscando letra sincronizada...</div>';
    try {
      const params = new URLSearchParams({
        title: track.title || '',
        artist: track.artist || '',
        album: track.album || '',
        durationSec: String(Math.round((track.durationMs || 0) / 1000)),
      });
      const resp = await fetch(`/api/lyrics?${params}`);
      if (!resp.ok) throw new Error();
      const data = await resp.json();
      if (!state.currentTrack || state.currentTrack.id !== track.id) return;
      state.lyrics = data;
      if (data.found && Array.isArray(data.synced) && data.synced.length > 0) {
        box.innerHTML = data.synced
          .map((l, idx) => `<div class="lyric-line" data-lyric-idx="${idx}" data-ms="${l.timeMs}">${esc(l.text)}</div>`)
          .join('');
        box.querySelectorAll('.lyric-line').forEach((el) => {
          el.addEventListener('click', () => seekTo(Number(el.dataset.ms) / 1000));
        });
      } else if (data.found && data.plain) {
        box.innerHTML = `<div class="lyric-plain">${esc(data.plain)}</div>`;
      } else {
        box.innerHTML = '<div class="empty-card">Letra não encontrada para esta faixa.</div>';
      }
    } catch {
      box.innerHTML = '<div class="empty-card">Não foi possível carregar a letra agora.</div>';
    }
  }

  let lastActiveLyricIdx = -1;
  function highlightActiveLyric(posMs) {
    if (!state.lyrics || !Array.isArray(state.lyrics.synced) || state.lyrics.synced.length === 0) return;
    const lines = state.lyrics.synced;
    let active = -1;
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].timeMs <= posMs + 250) active = i;
      else break;
    }
    if (active === lastActiveLyricIdx) return;
    lastActiveLyricIdx = active;
    const container = document.getElementById('lyrics-container');
    container.querySelectorAll('.lyric-line').forEach((el, idx) => {
      const isAct = idx === active;
      el.classList.toggle('is-active', isAct);
      if (isAct && document.getElementById('now-pane-lyrics').classList.contains('is-active')) {
        el.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }
    });
  }

  // --- LOCAL LIBRARY & CLOUD SYNC ---
  function saveRecent(track) {
    state.recent = [track, ...state.recent.filter((t) => t.id !== track.id)].slice(0, 12);
    saveJson(STORAGE_KEYS.recent, state.recent);
    renderHome();
  }

  function upsertTrackLocal(track) {
    const idx = state.tracks.findIndex((t) => t.id === track.id);
    if (idx === -1) {
      state.tracks.unshift({ ...track, isLiked: Boolean(track.isLiked), addedAt: Date.now() });
    } else {
      state.tracks[idx] = { ...state.tracks[idx], ...track, isLiked: state.tracks[idx].isLiked };
    }
    saveJson(STORAGE_KEYS.tracks, state.tracks);
  }

  function toggleLikeTrack(track) {
    upsertTrackLocal(track);
    const t = state.tracks.find((x) => x.id === track.id);
    if (!t) return;
    t.isLiked = !t.isLiked;
    saveJson(STORAGE_KEYS.tracks, state.tracks);
    updateLikeButton();
    renderLibrary();
    toast(t.isLiked ? 'Adicionada às Curtidas' : 'Removida das Curtidas');
    scheduleCloudUpload();
  }

  function scheduleCloudUpload() {
    if (!state.user || state.user.authMethod !== 'google') return;
    clearTimeout(state.syncDebounce);
    state.syncDebounce = setTimeout(() => uploadCloudBackup(true), 2200);
  }

  async function restoreCloudBackup(silent = false) {
    if (!state.user || state.user.authMethod !== 'google') return;
    const statusEl = document.getElementById('sync-status-text');
    statusEl.textContent = 'Sincronizando com a nuvem...';
    try {
      const resp = await fetch(`/api/sync/restore?userKey=${encodeURIComponent(state.user.id)}`);
      if (resp.status === 404) {
        statusEl.textContent = 'Conta conectada. Suas playlists serão salvas automaticamente.';
        return;
      }
      if (!resp.ok) throw new Error('Falha ao restaurar');
      const data = await resp.json();
      const cloudTracks = (data.tracks || []).map((t) => ({
        id: t.id,
        title: t.title,
        artist: t.artist,
        album: t.album || '',
        durationMs: Number(t.duration_ms || t.durationMs || 180000),
        source: t.source || 'catalog',
        sourceUri: t.source_uri || t.sourceUri || '',
        artworkUrl: t.artwork_url || t.artworkUrl || null,
        isLiked: Boolean(t.is_liked || t.isLiked),
        addedAt: Number(t.added_at || Date.now()),
      }));
      const cloudPlaylists = (data.playlists || []).map((p, idx) => ({
        id: p.id,
        name: p.name,
        description: p.description || '',
        coverColorValue: Number(p.cover_color || 0xFF00E5FF),
        trackIds: Array.isArray(p.track_ids) ? p.track_ids : [],
        createdAt: Number(p.created_at || Date.now()),
        sortOrder: Number(p.sort_order ?? idx),
      })).sort((a, b) => a.sortOrder - b.sortOrder);

      if (cloudTracks.length > 0) {
        state.tracks = cloudTracks;
        saveJson(STORAGE_KEYS.tracks, state.tracks);
      }
      if (cloudPlaylists.length > 0) {
        state.playlists = cloudPlaylists;
        saveJson(STORAGE_KEYS.playlists, state.playlists);
      }
      renderHome();
      renderLibrary();
      statusEl.textContent = `Sincronizado: ${state.playlists.length} playlists e ${state.tracks.length} músicas`;
      if (!silent) toast('Biblioteca sincronizada com sucesso.');
    } catch {
      statusEl.textContent = 'Não foi possível sincronizar agora.';
    }
  }

  async function uploadCloudBackup(silent = false) {
    if (!state.user || state.user.authMethod !== 'google') return;
    try {
      await fetch('/api/sync/backup', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          userKey: state.user.id,
          displayName: state.user.displayName,
          tracks: state.tracks.map((t) => ({
            id: t.id,
            title: t.title,
            artist: t.artist,
            album: t.album || '',
            duration_ms: t.durationMs || 180000,
            source: t.source || 'catalog',
            source_uri: t.sourceUri || '',
            artwork_url: t.artworkUrl || null,
            accent_color: 0xFF00E5FF,
            is_liked: t.isLiked ? 1 : 0,
            added_at: t.addedAt || Date.now(),
          })),
          playlists: state.playlists.map((p, idx) => ({
            id: p.id,
            name: p.name,
            description: p.description || '',
            cover_color: p.coverColorValue || 0xFF00E5FF,
            cover_image_path: null,
            created_at: p.createdAt || Date.now(),
            sort_order: idx,
            track_ids: p.trackIds || [],
          })),
          playEvents: [],
        }),
      });
      if (!silent) toast('Backup salvo na nuvem.');
    } catch {}
  }

  // --- RENDER TRACK ROW ---
  function renderTrackList(container, tracks, { playlistId = null } = {}) {
    if (!tracks || tracks.length === 0) {
      container.innerHTML = '<div class="empty-card">Nenhuma música por aqui ainda.</div>';
      return;
    }
    container.innerHTML = tracks.map((t) => {
      const playing = state.currentTrack && state.currentTrack.id === t.id;
      const liked = isLiked(t.id);
      return `
        <div class="track-row ${playing ? 'is-playing' : ''}" data-track-id="${esc(t.id)}">
          <img class="track-art" src="${esc(artworkFor(t))}" alt="" loading="lazy" />
          <div class="track-meta">
            <span class="track-title">${esc(t.title)}</span>
            <span class="track-artist">${esc(t.artist)}</span>
          </div>
          <div class="track-actions">
            <button type="button" class="icon-btn sm ${liked ? 'is-active' : ''}" data-action="like" aria-label="Curtir">${liked ? ICONS.heartFilled : ICONS.heart}</button>
            ${playlistId
              ? `<button type="button" class="icon-btn sm" data-action="remove" aria-label="Remover da playlist" title="Remover da playlist">${ICONS.minus}</button>`
              : `<button type="button" class="icon-btn sm" data-action="addpl" aria-label="Adicionar à playlist" title="Adicionar à playlist">${ICONS.plus}</button>`
            }
          </div>
        </div>`;
    }).join('');

    container.querySelectorAll('.track-row').forEach((row, idx) => {
      const track = tracks[idx];
      row.addEventListener('click', (e) => {
        const btn = e.target.closest('button[data-action]');
        if (btn) {
          e.stopPropagation();
          const act = btn.dataset.action;
          if (act === 'like') toggleLikeTrack(track);
          else if (act === 'addpl') openAddToPlaylistModal(track);
          else if (act === 'remove' && playlistId) removeTrackFromPlaylist(playlistId, track.id);
          return;
        }
        playTrack(track, tracks);
      });
    });
  }

  function renderAllListsHighlight() {
    const activeId = state.currentTrack ? state.currentTrack.id : null;
    document.querySelectorAll('.track-row').forEach((row) => {
      row.classList.toggle('is-playing', row.dataset.trackId === activeId);
    });
  }

  // --- HOME ---
  function renderHome() {
    const user = state.user;
    document.getElementById('home-greeting-title').textContent = user
      ? `Olá, ${user.displayName.split(' ')[0]}`
      : 'O que vamos ouvir hoje?';

    const plBlock = document.getElementById('home-playlists-block');
    const plRow = document.getElementById('home-playlists-row');
    if (state.playlists.length > 0) {
      plBlock.hidden = false;
      plRow.innerHTML = state.playlists.slice(0, 8).map((pl) => {
        const firstTrack = state.tracks.find((t) => pl.trackIds && pl.trackIds[0] === t.id);
        const cover = firstTrack && firstTrack.artworkUrl
          ? `<img src="${esc(firstTrack.artworkUrl)}" alt="" loading="lazy" />`
          : esc((pl.name || 'P')[0].toUpperCase());
        return `
          <div class="pl-mini-card" data-open-pl="${esc(pl.id)}">
            <div class="pl-mini-cover">${cover}</div>
            <strong>${esc(pl.name)}</strong>
            <span>${(pl.trackIds || []).length} músicas</span>
          </div>`;
      }).join('');
      plRow.querySelectorAll('[data-open-pl]').forEach((card) => {
        card.addEventListener('click', () => {
          switchTab('library');
          openPlaylist(card.dataset.openPl);
        });
      });
    } else {
      plBlock.hidden = true;
    }

    const recBlock = document.getElementById('home-recent-block');
    if (state.recent.length > 0) {
      recBlock.hidden = false;
      renderTrackList(document.getElementById('home-recent-list'), state.recent.slice(0, 6));
    } else {
      recBlock.hidden = true;
    }

    renderTrendingHome();
    renderFeaturedArtistsHome();
    renderTrackList(document.getElementById('home-creators-list'), state.creatorTracks.slice(0, 10));
  }

  function renderTrendingHome() {
    const spotlightEl = document.getElementById('home-spotlight');
    const rowEl = document.getElementById('home-trending-row');
    const list = state.trendingTracks || [];

    if (list.length === 0) {
      spotlightEl.hidden = true;
      rowEl.innerHTML = '<div class="empty-card" style="width:100%">Carregando músicas em alta...</div>';
      return;
    }

    const top = list[0];
    spotlightEl.hidden = false;
    spotlightEl.innerHTML = `
      <div class="spotlight-card" id="spotlight-play-card">
        <img class="spotlight-art" src="${esc(artworkFor(top))}" alt="" />
        <div class="spotlight-body">
          <span class="spotlight-badge">Top 1 em alta</span>
          <h3>${esc(top.title)}</h3>
          <p>${esc(top.artist)}</p>
          <button type="button" class="pill-btn primary sm" id="spotlight-play-btn">${ICONS.play}<span>Ouvir agora</span></button>
        </div>
      </div>`;
    const playTop = () => playTrack(top, list);
    document.getElementById('spotlight-play-card').addEventListener('click', playTop);
    document.getElementById('spotlight-play-btn').addEventListener('click', (e) => {
      e.stopPropagation();
      playTop();
    });

    rowEl.innerHTML = list.map((t, idx) => {
      const playing = state.currentTrack && state.currentTrack.id === t.id;
      return `
        <div class="trend-card ${playing ? 'is-playing' : ''}" data-trend-idx="${idx}">
          <div class="trend-cover-wrap">
            <img src="${esc(artworkFor(t))}" alt="" loading="lazy" />
            <div class="trend-rank">#${idx + 1}</div>
            <div class="trend-play-badge">${playing && state.isPlaying ? ICONS.pause : ICONS.play}</div>
          </div>
          <strong>${esc(t.title)}</strong>
          <span class="trend-artist">${esc(t.artist)}</span>
        </div>`;
    }).join('');

    rowEl.querySelectorAll('[data-trend-idx]').forEach((card) => {
      const idx = Number(card.dataset.trendIdx);
      card.addEventListener('click', () => playTrack(list[idx], list));
    });
  }

  function renderFeaturedArtistsHome() {
    const block = document.getElementById('home-artists-block');
    const row = document.getElementById('home-artists-row');
    const artists = state.featuredArtists || [];
    if (artists.length === 0) {
      block.hidden = true;
      return;
    }
    block.hidden = false;
    row.innerHTML = artists.map((a) => `
      <div class="artist-circle-card" data-artist-name="${esc(a.name)}">
        <img src="${esc(a.pictureUrl || '/assets/zynk_icon.png')}" alt="" loading="lazy" />
        <span>${esc(a.name)}</span>
      </div>`).join('');
    row.querySelectorAll('[data-artist-name]').forEach((card) => {
      card.addEventListener('click', () => {
        const name = card.dataset.artistName;
        switchTab('search');
        document.getElementById('search-input').value = name;
        runSearch(name);
      });
    });
  }

  async function loadTrendingAndArtists() {
    try {
      const [trendResp, artResp] = await Promise.all([
        fetch('/api/trending'),
        fetch('/api/featured-artists'),
      ]);
      if (trendResp.ok) {
        const td = await trendResp.json();
        state.trendingTracks = td.tracks || [];
      }
      if (artResp.ok) {
        const ad = await artResp.json();
        state.featuredArtists = ad.artists || [];
      }
      renderHome();
    } catch {}
  }

  async function loadCreatorTracks() {
    try {
      const resp = await fetch('/api/creators/tracks');
      if (!resp.ok) return;
      const data = await resp.json();
      state.creatorTracks = data.tracks || [];
      renderHome();
    } catch {}
  }

  // --- SEARCH ---
  function renderSearchHistory() {
    const block = document.getElementById('search-history-block');
    const wrap = document.getElementById('search-history-chips');
    if (state.searchHistory.length === 0) {
      block.hidden = true;
      return;
    }
    block.hidden = false;
    wrap.innerHTML = state.searchHistory.map((q) => `<button type="button" class="chip">${esc(q)}</button>`).join('');
    wrap.querySelectorAll('.chip').forEach((c) => {
      c.addEventListener('click', () => {
        document.getElementById('search-input').value = c.textContent;
        runSearch(c.textContent);
      });
    });
  }

  async function runSearch(query) {
    const q = (query || '').trim();
    if (!q) return;
    state.searchHistory = [q, ...state.searchHistory.filter((x) => x.toLowerCase() !== q.toLowerCase())].slice(0, 8);
    saveJson(STORAGE_KEYS.history, state.searchHistory);
    renderSearchHistory();

    const status = document.getElementById('search-status');
    const topArtistEl = document.getElementById('search-top-artist');
    const resBlock = document.getElementById('search-results-block');
    status.textContent = `Buscando "${q}"...`;
    status.hidden = false;
    topArtistEl.hidden = true;
    resBlock.hidden = true;

    try {
      const resp = await fetch(`/api/search?q=${encodeURIComponent(q)}`);
      if (!resp.ok) throw new Error();
      const data = await resp.json();
      const tracks = data.tracks || [];
      status.hidden = tracks.length > 0;
      if (tracks.length === 0) {
        status.textContent = `Nenhum resultado encontrado para "${q}".`;
        return;
      }

      if (data.topArtist) {
        topArtistEl.hidden = false;
        topArtistEl.innerHTML = `
          <div class="artist-spotlight">
            <img src="${esc(data.topArtist.pictureUrl || '/assets/zynk_icon.png')}" alt="" />
            <div>
              <p class="eyebrow">ARTISTA</p>
              <h3>${esc(data.topArtist.name)}</h3>
            </div>
          </div>`;
      }

      resBlock.hidden = false;
      renderTrackList(document.getElementById('search-results-list'), tracks);
    } catch {
      status.textContent = 'Erro ao buscar. Verifique sua conexão e tente de novo.';
      status.hidden = false;
    }
  }

  // --- LIBRARY & PLAYLISTS ---
  function tracksForPlaylist(pl) {
    const byId = new Map(state.tracks.map((t) => [t.id, t]));
    return (pl.trackIds || []).map((id) => byId.get(id)).filter(Boolean);
  }

  function renderLibrary() {
    if (state.openPlaylistId) {
      const pl = state.playlists.find((p) => p.id === state.openPlaylistId);
      if (pl) {
        renderPlaylistDetail(pl);
        return;
      }
      state.openPlaylistId = null;
    }
    document.getElementById('library-overview').hidden = false;
    document.getElementById('playlist-detail-view').hidden = true;

    document.getElementById('lib-playlists-panel').hidden = state.libTab !== 'playlists';
    document.getElementById('lib-liked-panel').hidden = state.libTab !== 'liked';
    document.getElementById('lib-all-panel').hidden = state.libTab !== 'all';

    const grid = document.getElementById('lib-playlists-grid');
    if (state.playlists.length === 0) {
      grid.innerHTML = '<div class="empty-card" style="grid-column:1/-1">Crie sua primeira playlist ou faça login com Google para sincronizar do PC e Android.</div>';
    } else {
      grid.innerHTML = state.playlists.map((pl) => {
        const list = tracksForPlaylist(pl);
        const cover = list[0] && list[0].artworkUrl
          ? `<img src="${esc(list[0].artworkUrl)}" alt="" loading="lazy" />`
          : esc((pl.name || 'P')[0].toUpperCase());
        return `
          <div class="playlist-card" data-open-pl="${esc(pl.id)}">
            <div class="pl-mini-cover">${cover}</div>
            <strong>${esc(pl.name)}</strong>
            <span class="muted xs">${list.length} músicas</span>
          </div>`;
      }).join('');
      grid.querySelectorAll('[data-open-pl]').forEach((el) => {
        el.addEventListener('click', () => openPlaylist(el.dataset.openPl));
      });
    }

    renderTrackList(document.getElementById('lib-liked-list'), state.tracks.filter((t) => t.isLiked));
    renderTrackList(document.getElementById('lib-all-list'), state.tracks);
  }

  function openPlaylist(id) {
    state.openPlaylistId = id;
    renderLibrary();
  }

  function renderPlaylistDetail(pl) {
    document.getElementById('library-overview').hidden = true;
    document.getElementById('playlist-detail-view').hidden = false;
    const list = tracksForPlaylist(pl);
    const hero = document.getElementById('playlist-detail-hero');
    hero.innerHTML = `
      <div>
        <p class="eyebrow">PLAYLIST</p>
        <h1>${esc(pl.name)}</h1>
        <p class="muted sm">${list.length} músicas</p>
      </div>
      <div class="row-gap">
        <button type="button" class="pill-btn primary sm" id="pl-play-btn">${ICONS.play}<span>Tocar</span></button>
        <button type="button" class="pill-btn secondary sm" id="pl-shuffle-btn">${ICONS.shuffle}<span>Aleatório</span></button>
        <button type="button" class="pill-btn danger sm" id="pl-del-btn">Excluir</button>
      </div>`;

    document.getElementById('pl-play-btn').addEventListener('click', () => {
      if (list.length > 0) playTrack(list[0], list);
    });
    document.getElementById('pl-shuffle-btn').addEventListener('click', () => {
      if (list.length === 0) return;
      const shuffled = [...list].sort(() => Math.random() - 0.5);
      playTrack(shuffled[0], shuffled);
    });
    document.getElementById('pl-del-btn').addEventListener('click', () => {
      state.playlists = state.playlists.filter((p) => p.id !== pl.id);
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      state.openPlaylistId = null;
      renderHome();
      renderLibrary();
      scheduleCloudUpload();
      toast('Playlist excluída.');
    });

    renderTrackList(document.getElementById('playlist-detail-tracks'), list, { playlistId: pl.id });
  }

  function createPlaylistPrompt() {
    const name = window.prompt('Nome da nova playlist:');
    if (!name || !name.trim()) return;
    const pl = {
      id: `pl_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
      name: name.trim(),
      description: '',
      coverColorValue: 0xFF00E5FF,
      trackIds: [],
      createdAt: Date.now(),
      sortOrder: 0,
    };
    state.playlists.unshift(pl);
    saveJson(STORAGE_KEYS.playlists, state.playlists);
    renderHome();
    renderLibrary();
    scheduleCloudUpload();
    toast(`Playlist "${pl.name}" criada.`);
  }

  function openAddToPlaylistModal(track) {
    state.pendingPlaylistTrack = track;
    const modal = document.getElementById('add-pl-modal');
    const listEl = document.getElementById('add-pl-list');
    if (state.playlists.length === 0) {
      listEl.innerHTML = '<div class="empty-card">Você ainda não tem playlists. Crie uma na aba Biblioteca.</div>';
    } else {
      listEl.innerHTML = state.playlists.map((pl) => `
        <button type="button" class="pill-btn secondary full" data-add-pl-id="${esc(pl.id)}">
          ${ICONS.plus}<span>${esc(pl.name)} (${(pl.trackIds || []).length})</span>
        </button>`).join('');
      listEl.querySelectorAll('[data-add-pl-id]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const pl = state.playlists.find((p) => p.id === btn.dataset.addPlId);
          if (pl && state.pendingPlaylistTrack) {
            upsertTrackLocal(state.pendingPlaylistTrack);
            if (!pl.trackIds.includes(state.pendingPlaylistTrack.id)) {
              pl.trackIds.push(state.pendingPlaylistTrack.id);
              saveJson(STORAGE_KEYS.playlists, state.playlists);
              renderHome();
              renderLibrary();
              scheduleCloudUpload();
              toast(`Adicionada em "${pl.name}".`);
            } else {
              toast('Essa música já está nessa playlist.');
            }
          }
          modal.hidden = true;
        });
      });
    }
    modal.hidden = false;
  }

  function removeTrackFromPlaylist(playlistId, trackId) {
    const pl = state.playlists.find((p) => p.id === playlistId);
    if (!pl) return;
    pl.trackIds = (pl.trackIds || []).filter((id) => id !== trackId);
    saveJson(STORAGE_KEYS.playlists, state.playlists);
    renderHome();
    renderLibrary();
    scheduleCloudUpload();
    toast('Música removida da playlist.');
  }

  function renderQueue() {
    renderTrackList(document.getElementById('queue-list'), state.queue);
  }

  // --- ZYNK JAM ---
  async function createJamRoom() {
    const u = state.user || { id: `guest_${Date.now()}`, displayName: 'Ouvinte iOS', photoUrl: null };
    try {
      const resp = await fetch('/api/jam/create', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          hostId: u.id,
          hostName: u.displayName,
          hostPhotoUrl: u.photoUrl,
          currentTrack: state.currentTrack,
          isPlaying: state.isPlaying,
          positionMs: Math.round(state.positionSec * 1000),
        }),
      });
      if (!resp.ok) throw new Error();
      const room = await resp.json();
      enterJamState(room, true, u);
      toast(`Sala ${room.code} criada.`);
    } catch {
      toast('Erro ao criar sala Zynk Jam.');
    }
  }

  async function joinJamRoom() {
    const raw = document.getElementById('jam-code-input').value.trim().toUpperCase();
    if (!raw) return;
    const code = raw.startsWith('ZYNK-') ? raw : `ZYNK-${raw}`;
    const u = state.user || { id: `guest_${Date.now()}`, displayName: 'Ouvinte iOS', photoUrl: null };
    try {
      const resp = await fetch(`/api/jam/${encodeURIComponent(code)}/join`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ memberId: u.id, userName: u.displayName, photoUrl: u.photoUrl }),
      });
      const data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Sala não encontrada');
      enterJamState(data, false, u);
      toast(`Conectado à sala ${data.code}.`);
    } catch (err) {
      toast(err.message || 'Sala não encontrada.');
    }
  }

  function enterJamState(room, isHost, user) {
    state.jam = { code: room.code, isHost, user, room };
    renderJamUi();
    clearInterval(state.jamPollTimer);
    state.jamPollTimer = setInterval(pollJamRoom, 3500);
  }

  async function pollJamRoom() {
    if (!state.jam) return;
    const { code, user, isHost } = state.jam;
    try {
      const q = new URLSearchParams({ memberId: user.id, userName: user.displayName });
      const resp = await fetch(`/api/jam/${encodeURIComponent(code)}?${q}`);
      if (!resp.ok) return;
      const room = await resp.json();
      state.jam.room = room;
      renderJamUi();
      if (!isHost && room.currentTrack) {
        if (!state.currentTrack || state.currentTrack.id !== room.currentTrack.id) {
          await playTrack(room.currentTrack);
        }
        const targetSec = (room.livePositionMs || room.positionMs || 0) / 1000;
        if (Math.abs(targetSec - state.positionSec) > 6.5) {
          seekTo(targetSec);
        }
      }
    } catch {}
  }

  async function pushJamState() {
    if (!state.jam || !state.jam.isHost) return;
    try {
      await fetch(`/api/jam/${encodeURIComponent(state.jam.code)}/state`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          memberId: state.jam.user.id,
          currentTrack: state.currentTrack,
          isPlaying: state.isPlaying,
          positionMs: Math.round(state.positionSec * 1000),
        }),
      });
    } catch {}
  }

  function leaveJamRoom() {
    if (!state.jam) return;
    const { code, user } = state.jam;
    fetch(`/api/jam/${encodeURIComponent(code)}/leave`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ memberId: user.id }),
    }).catch(() => {});
    clearInterval(state.jamPollTimer);
    state.jam = null;
    renderJamUi();
    toast('Você saiu da sala.');
  }

  function renderJamUi() {
    const lobby = document.getElementById('jam-lobby');
    const roomBox = document.getElementById('jam-room');
    if (!state.jam) {
      lobby.hidden = false;
      roomBox.hidden = true;
      return;
    }
    lobby.hidden = true;
    roomBox.hidden = false;
    const room = state.jam.room;
    document.getElementById('jam-room-code').textContent = room.code;
    const members = room.members || [];
    document.getElementById('jam-members-list').innerHTML = members.map((m) => `
      <span class="jam-member-pill">
        ${m.photoUrl ? `<img src="${esc(m.photoUrl)}" alt="" />` : ''}
        <span>${esc(m.name)}</span>
        ${m.isHost ? '<span class="host-tag">Host</span>' : ''}
      </span>`).join('');
    document.getElementById('jam-now-playing').innerHTML = room.currentTrack
      ? `<p class="muted sm">Tocando na sala: <strong>${esc(room.currentTrack.title)}</strong> — ${esc(room.currentTrack.artist)}</p>`
      : '<p class="muted sm">Nenhuma música tocando ainda. Busque uma faixa e dê play.</p>';
  }

  // --- GOOGLE LOGIN & PROFILE ---
  async function startGoogleLogin() {
    try {
      const resp = await fetch('/api/auth/google/start', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ mode: 'web' }),
      });
      const data = await resp.json();
      if (!resp.ok || !data.authUrl) throw new Error(data.error || 'Login indisponível');
      window.location.href = data.authUrl;
    } catch (err) {
      toast(err.message || 'Erro ao iniciar login com Google.');
    }
  }

  async function handleAuthCallbackFromUrl() {
    const params = new URLSearchParams(window.location.search);
    const authState = params.get('authState');
    const authError = params.get('authError');
    if (authError) {
      toast(authError);
      window.history.replaceState({}, '', '/app');
      return;
    }
    if (!authState) return;
    window.history.replaceState({}, '', '/app');
    try {
      const resp = await fetch(`/api/auth/google/poll/${encodeURIComponent(authState)}`);
      const data = await resp.json();
      if (data.status === 'done' && data.user) {
        state.user = data.user;
        state.guestMode = false;
        localStorage.removeItem(STORAGE_KEYS.guestDismissed);
        saveJson(STORAGE_KEYS.user, state.user);
        updateAuthGate();
        renderProfile();
        renderHome();
        toast(`Bem-vindo, ${state.user.displayName}.`);
        await restoreCloudBackup(false);
        await refreshSocialProfile();
      }
    } catch {
      toast('Falha ao concluir login Google.');
    }
  }

  function renderProfile() {
    const u = state.user;
    const hImg = document.getElementById('header-avatar-img');
    const hFall = document.getElementById('header-avatar-fallback');
    const pImg = document.getElementById('profile-avatar-img');
    const pLet = document.getElementById('profile-avatar-letter');

    if (u) {
      const initial = (u.displayName || 'Z')[0].toUpperCase();
      document.getElementById('profile-name').textContent = u.displayName;
      document.getElementById('profile-email').textContent = u.email || 'Conta Google conectada';
      document.getElementById('profile-auth-actions').hidden = true;
      document.getElementById('profile-logged-actions').hidden = false;
      document.getElementById('profile-social-counts').hidden = false;
      if (u.photoUrl) {
        hImg.src = u.photoUrl; hImg.hidden = false; hFall.hidden = true;
        pImg.src = u.photoUrl; pImg.hidden = false; pLet.hidden = true;
      } else {
        hImg.hidden = true; hFall.hidden = false; hFall.textContent = initial;
        pImg.hidden = true; pLet.hidden = false; pLet.textContent = initial;
      }
    } else {
      document.getElementById('profile-name').textContent = 'Visitante';
      document.getElementById('profile-email').textContent = 'Entre com sua conta Google para sincronizar playlists do PC e Android.';
      document.getElementById('profile-auth-actions').hidden = false;
      document.getElementById('profile-logged-actions').hidden = true;
      document.getElementById('profile-social-counts').hidden = true;
      hImg.hidden = true; hFall.hidden = false; hFall.textContent = 'Z';
      pImg.hidden = true; pLet.hidden = false; pLet.textContent = 'Z';
    }
  }

  async function refreshSocialProfile() {
    if (!state.user) return;
    try {
      const resp = await fetch(`/api/social/profile/${encodeURIComponent(state.user.id)}?viewerId=${encodeURIComponent(state.user.id)}`);
      if (!resp.ok) return;
      const data = await resp.json();
      document.getElementById('followers-count').textContent = String(data.followersCount || 0);
      document.getElementById('following-count').textContent = String(data.followingCount || 0);
      state.followingIds = new Set((data.following || []).map((x) => x.userId || x.id));
    } catch {}
  }

  async function searchPeople(q) {
    const box = document.getElementById('social-search-results');
    const trimmed = q.trim();
    if (trimmed.length < 3) {
      box.innerHTML = '<p class="muted sm">Digite pelo menos 3 letras do nome.</p>';
      return;
    }
    box.innerHTML = '<p class="muted sm">Buscando...</p>';
    try {
      const viewer = state.user ? state.user.id : '';
      const resp = await fetch(`/api/social/search?q=${encodeURIComponent(trimmed)}&viewerId=${encodeURIComponent(viewer)}`);
      const data = await resp.json();
      const users = data.users || [];
      if (users.length === 0) {
        box.innerHTML = '<p class="muted sm">Nenhum usuário encontrado com esse nome.</p>';
        return;
      }
      box.innerHTML = users.map((u) => {
        const isF = Boolean(u.isFollowing) || state.followingIds.has(u.userId);
        return `
          <div class="social-row">
            <div>
              <strong>${esc(u.displayName)}</strong>
              <p class="muted xs">${u.followersCount || 0} seguidores</p>
            </div>
            ${state.user && u.userId !== state.user.id
              ? `<button type="button" class="pill-btn ${isF ? 'secondary' : 'primary'} sm" data-follow-id="${esc(u.userId)}">${isF ? 'Seguindo' : 'Seguir'}</button>`
              : ''}
          </div>`;
      }).join('');
      box.querySelectorAll('[data-follow-id]').forEach((btn) => {
        btn.addEventListener('click', async () => {
          if (!state.user) return toast('Entre com Google para seguir pessoas.');
          const targetId = btn.dataset.followId;
          const resp2 = await fetch('/api/social/follow', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ followerId: state.user.id, targetId }),
          });
          if (resp2.ok) {
            const d = await resp2.json();
            btn.textContent = d.following ? 'Seguindo' : 'Seguir';
            btn.className = `pill-btn ${d.following ? 'secondary' : 'primary'} sm`;
            refreshSocialProfile();
          }
        });
      });
    } catch {
      box.innerHTML = '<p class="muted sm">Erro ao buscar perfis.</p>';
    }
  }

  // --- NAVIGATION & SHEETS ---
  function switchTab(tab) {
    document.querySelectorAll('.view').forEach((v) => v.classList.toggle('is-active', v.dataset.view === tab));
    document.querySelectorAll('.tab-item').forEach((b) => b.classList.toggle('is-active', b.dataset.tab === tab));
    document.getElementById('app-main').scrollTop = 0;
  }

  function openNowSheet() {
    const sheet = document.getElementById('now-sheet');
    sheet.classList.add('is-open');
    sheet.setAttribute('aria-hidden', 'false');
  }

  function closeNowSheet() {
    const sheet = document.getElementById('now-sheet');
    sheet.classList.remove('is-open');
    sheet.setAttribute('aria-hidden', 'true');
    if (state.showVideo) {
      state.showVideo = false;
      document.getElementById('yt-dock').classList.remove('is-visible');
      document.getElementById('toggle-video-btn').textContent = 'Mostrar vídeo';
    }
  }

  // --- WIRE EVENTS ---
  document.getElementById('login-google-btn').addEventListener('click', startGoogleLogin);
  document.getElementById('login-guest-btn').addEventListener('click', () => {
    state.guestMode = true;
    localStorage.setItem(STORAGE_KEYS.guestDismissed, '1');
    updateAuthGate();
  });

  document.querySelectorAll('.tab-item').forEach((b) => b.addEventListener('click', () => switchTab(b.dataset.tab)));
  document.querySelectorAll('[data-go-tab]').forEach((b) => b.addEventListener('click', () => switchTab(b.dataset.goTab)));
  document.getElementById('brand-home-btn').addEventListener('click', () => switchTab('home'));
  document.getElementById('header-avatar-btn').addEventListener('click', () => switchTab('profile'));
  document.getElementById('home-search-trigger').addEventListener('click', () => {
    switchTab('search');
    setTimeout(() => document.getElementById('search-input').focus(), 80);
  });
  document.getElementById('play-all-trending-btn').addEventListener('click', () => {
    if (state.trendingTracks.length > 0) {
      playTrack(state.trendingTracks[0], state.trendingTracks);
    }
  });

  document.getElementById('dismiss-ios-banner').addEventListener('click', () => {
    const banner = document.getElementById('ios-install-banner');
    banner.hidden = true;
    banner.style.display = 'none';
    localStorage.setItem(STORAGE_KEYS.iosBannerDismissed, '1');
  });

  // Search
  const searchInput = document.getElementById('search-input');
  const searchClear = document.getElementById('search-clear-btn');
  searchInput.addEventListener('input', () => { searchClear.hidden = !searchInput.value; });
  searchClear.addEventListener('click', () => { searchInput.value = ''; searchClear.hidden = true; searchInput.focus(); });
  document.getElementById('search-form').addEventListener('submit', (e) => {
    e.preventDefault();
    runSearch(searchInput.value);
  });
  document.getElementById('clear-history-btn').addEventListener('click', () => {
    state.searchHistory = [];
    saveJson(STORAGE_KEYS.history, []);
    renderSearchHistory();
  });

  // Library
  document.getElementById('new-playlist-btn').addEventListener('click', createPlaylistPrompt);
  document.getElementById('playlist-back-btn').addEventListener('click', () => {
    state.openPlaylistId = null;
    renderLibrary();
  });
  document.querySelectorAll('[data-lib-tab]').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.libTab = btn.dataset.libTab;
      document.querySelectorAll('[data-lib-tab]').forEach((b) => b.classList.toggle('is-active', b === btn));
      renderLibrary();
    });
  });

  // Mini & Now Playing
  document.getElementById('mini-expand-btn').addEventListener('click', openNowSheet);
  document.getElementById('now-collapse-btn').addEventListener('click', closeNowSheet);
  document.getElementById('mini-play-btn').addEventListener('click', togglePlayPause);
  document.getElementById('mini-next-btn').addEventListener('click', () => nextTrack(false));
  document.getElementById('mini-close-btn').addEventListener('click', closePlayer);
  document.getElementById('now-close-btn').addEventListener('click', closePlayer);
  document.getElementById('btn-play').addEventListener('click', togglePlayPause);
  document.getElementById('btn-next').addEventListener('click', () => nextTrack(false));
  document.getElementById('btn-prev').addEventListener('click', prevTrack);
  document.getElementById('btn-shuffle').addEventListener('click', (e) => {
    state.shuffle = !state.shuffle;
    e.currentTarget.classList.toggle('is-active', state.shuffle);
    toast(state.shuffle ? 'Modo aleatório ativado.' : 'Modo aleatório desativado.');
  });
  document.getElementById('btn-repeat').addEventListener('click', (e) => {
    state.repeat = !state.repeat;
    e.currentTarget.classList.toggle('is-active', state.repeat);
    toast(state.repeat ? 'Repetir faixa ativado.' : 'Repetir faixa desativado.');
  });
  document.getElementById('now-like-btn').addEventListener('click', () => {
    if (state.currentTrack) toggleLikeTrack(state.currentTrack);
  });
  document.getElementById('now-add-pl-btn').addEventListener('click', () => {
    if (state.currentTrack) openAddToPlaylistModal(state.currentTrack);
  });
  document.getElementById('seek-slider').addEventListener('input', (e) => {
    const pct = Number(e.target.value) / 1000;
    seekTo(pct * (state.durationSec || 0));
  });
  document.getElementById('toggle-video-btn').addEventListener('click', (e) => {
    state.showVideo = !state.showVideo;
    document.getElementById('yt-dock').classList.toggle('is-visible', state.showVideo);
    e.currentTarget.textContent = state.showVideo ? 'Mostrar capa' : 'Mostrar vídeo';
  });
  document.querySelectorAll('[data-now-mode]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const m = btn.dataset.nowMode;
      document.querySelectorAll('[data-now-mode]').forEach((b) => b.classList.toggle('is-active', b === btn));
      document.querySelectorAll('.now-pane').forEach((p) => p.classList.toggle('is-active', p.id === `now-pane-${m}`));
    });
  });

  // Jam
  document.getElementById('jam-create-btn').addEventListener('click', createJamRoom);
  document.getElementById('jam-join-btn').addEventListener('click', joinJamRoom);
  document.getElementById('jam-leave-btn').addEventListener('click', leaveJamRoom);
  document.getElementById('jam-copy-btn').addEventListener('click', () => {
    if (!state.jam) return;
    navigator.clipboard?.writeText(state.jam.code).catch(() => {});
    toast(`Código ${state.jam.code} copiado.`);
  });

  // Profile & Social & Feedback
  document.getElementById('google-login-btn').addEventListener('click', startGoogleLogin);
  document.getElementById('sync-now-btn').addEventListener('click', () => restoreCloudBackup(false));
  document.getElementById('logout-btn').addEventListener('click', () => {
    state.user = null;
    state.guestMode = false;
    localStorage.removeItem(STORAGE_KEYS.user);
    localStorage.removeItem(STORAGE_KEYS.guestDismissed);
    closePlayer();
    renderProfile();
    renderHome();
    updateAuthGate();
    toast('Você saiu da conta.');
  });
  document.getElementById('social-search-form').addEventListener('submit', (e) => {
    e.preventDefault();
    searchPeople(document.getElementById('social-search-input').value);
  });
  document.getElementById('feedback-send-btn').addEventListener('click', async () => {
    const input = document.getElementById('feedback-input');
    const msg = input.value.trim();
    if (!msg) return toast('Escreva uma mensagem primeiro.');
    try {
      const resp = await fetch('/api/feedback', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          userId: state.user?.id || null,
          userName: state.user?.displayName || 'Usuário iOS/Web',
          category: 'iOS / Web',
          message: msg,
          platform: /iPhone|iPad|iPod/.test(navigator.userAgent) ? 'ios-pwa' : 'web-pwa',
          appVersion: '1.3.1-pwa',
        }),
      });
      if (resp.ok) {
        input.value = '';
        toast('Feedback enviado ao criador.');
      }
    } catch {
      toast('Falha ao enviar feedback.');
    }
  });

  // Modals
  const themeModal = document.getElementById('theme-modal');
  document.getElementById('open-theme-btn').addEventListener('click', () => { themeModal.hidden = false; });
  document.getElementById('close-theme-modal').addEventListener('click', () => { themeModal.hidden = true; });
  themeModal.addEventListener('click', (e) => { if (e.target === themeModal) themeModal.hidden = true; });
  document.querySelectorAll('[data-set-theme]').forEach((btn) => {
    btn.addEventListener('click', () => {
      applyTheme(btn.dataset.setTheme);
      themeModal.hidden = true;
      toast('Tema atualizado.');
    });
  });

  const addPlModal = document.getElementById('add-pl-modal');
  document.getElementById('close-add-pl-modal').addEventListener('click', () => { addPlModal.hidden = true; });
  addPlModal.addEventListener('click', (e) => { if (e.target === addPlModal) addPlModal.hidden = true; });

  // --- BOOT ---
  updatePlayButtons();
  updateLikeButton();
  updateAuthGate();
  maybeShowIosBanner();
  renderProfile();
  renderHome();
  renderSearchHistory();
  renderLibrary();
  loadTrendingAndArtists();
  loadCreatorTracks();
  handleAuthCallbackFromUrl().then(() => {
    if (state.user) {
      restoreCloudBackup(true);
      refreshSocialProfile();
    }
  });
})();
