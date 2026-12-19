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
    arrowUp: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="18 15 12 9 6 15"/></svg>',
    arrowDown: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="6 9 12 15 18 9"/></svg>',
    trash: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14H6L5 6"/><path d="M10 11v6"/><path d="M14 11v6"/></svg>',
    closeSm: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
  };

  const STORAGE_KEYS = {
    user: 'zynk_pwa_user_v1',
    guestDismissed: 'zynk_pwa_guest_v1',
    tracks: 'zynk_pwa_tracks_v1',
    playlists: 'zynk_pwa_playlists_v1',
    recent: 'zynk_pwa_recent_v1',
    history: 'zynk_pwa_search_history_v1',
    followedArtists: 'zynk_pwa_followed_artists_v1',
    playEvents: 'zynk_pwa_play_events_v1',
    shareActivity: 'zynk_pwa_share_activity_v1',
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
    followedArtists: new Set(loadJson(STORAGE_KEYS.followedArtists, [])),
    activeTab: 'home',
    previousTab: 'home',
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
    ytTriedIds: new Set(),
    ytUsedSecondarySearch: false,
    ytLastErrorAt: 0,
    playGen: 0,
    lyrics: null,
    openPlaylistId: null,
    openCollabCode: null,
    collabPlaylists: [],
    shareActivity: localStorage.getItem(STORAGE_KEYS.shareActivity) !== '0',
    friendsActivity: [],
    libTab: 'playlists',
    reorderingPlaylists: false,
    reorderingPlaylistTracks: false,
    playEvents: loadJson(STORAGE_KEYS.playEvents, []),
    recapAccSec: 0,
    recapTrackId: null,
    followersList: [],
    followingList: [],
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
        onError: async (ev) => {
          if (state.playbackMode !== 'youtube') return;
          const now = Date.now();
          if (now - state.ytLastErrorAt < 250) return; // debounce duplicate YT error events
          state.ytLastErrorAt = now;

          const errCode = Number((ev && ev.data) || 0);
          const failedId = state.ytCandidates[state.ytCandidateIdx];
          if (failedId && (errCode === 101 || errCode === 150)) {
            fetch(`/api/report-blocked?videoId=${encodeURIComponent(failedId)}&code=${errCode}`).catch(() => {});
          }

          const genAtErr = state.playGen;
          state.ytCandidateIdx += 1;
          while (
            state.ytCandidateIdx < state.ytCandidates.length &&
            state.ytTriedIds.has(state.ytCandidates[state.ytCandidateIdx])
          ) {
            state.ytCandidateIdx += 1;
          }

          if (state.ytCandidateIdx < state.ytCandidates.length) {
            const nextId = state.ytCandidates[state.ytCandidateIdx];
            state.ytTriedIds.add(nextId);
            setNotice('Buscando versão completa alternativa...');
            try {
              state.ytPlayer.loadVideoById(nextId);
            } catch {}
            return;
          }

          // 2nd-chance full-song search (strips remaster/feat tags + searches lyrics/audio)
          if (!state.ytUsedSecondarySearch && state.currentTrack) {
            state.ytUsedSecondarySearch = true;
            setNotice('Procurando versão completa alternativa...');
            const extra = await resolveExtraYouTubeCandidates(state.currentTrack);
            if (genAtErr !== state.playGen) return;
            const fresh = extra.filter((id) => !state.ytTriedIds.has(id));
            if (fresh.length > 0) {
              state.ytCandidates = [...state.ytCandidates, ...fresh];
              const nextId = state.ytCandidates[state.ytCandidateIdx];
              state.ytTriedIds.add(nextId);
              try {
                state.ytPlayer.loadVideoById(nextId);
              } catch {}
              return;
            }
          }

          if (state.currentTrack && state.currentTrack.sourceUri && /^https?:\/\//i.test(state.currentTrack.sourceUri)) {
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

  function cleanTitleForSearch(title) {
    return String(title || '')
      .replace(/\s*\([^)]*\)/g, '')
      .replace(/\s*\[[^\]]*\]/g, '')
      .replace(/\s*-\s*(remaster|live|ao vivo|acoustic|radio edit|single version).*$/i, '')
      .trim();
  }

  async function resolveExtraYouTubeCandidates(track) {
    const baseTitle = cleanTitleForSearch(track.title) || track.title || '';
    const artist = (track.artist || '').split(/[,&]/)[0].trim();
    const queries = [
      { title: `${baseTitle} lyrics`, artist },
      { title: `${baseTitle} audio`, artist },
    ];
    const found = [];
    for (const q of queries) {
      try {
        const params = new URLSearchParams({
          title: q.title,
          artist: q.artist,
          durationMs: String(track.durationMs || 0),
        });
        const resp = await fetch(`/api/resolve-youtube?${params}`);
        if (resp.ok) {
          const data = await resp.json();
          const list = Array.isArray(data.candidates) ? data.candidates : (data.videoId ? [data.videoId] : []);
          for (const id of list) {
            if (id && !found.includes(id)) found.push(id);
          }
        }
      } catch {}
    }
    return found;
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
    reportNowPlayingActivity(track, true);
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

      // If primary resolve returned nothing, try cleaned title + lyrics/audio right away
      if (candidates.length === 0 && gen === state.playGen) {
        candidates = await resolveExtraYouTubeCandidates(track);
      }
    }

    if (gen !== state.playGen) return;

    if (candidates.length > 0) {
      const yt = await waitForYouTubePlayer(8000);
      if (gen !== state.playGen) return;
      if (yt && typeof yt.loadVideoById === 'function') {
        state.playbackMode = 'youtube';
        state.ytCandidates = candidates;
        state.ytCandidateIdx = 0;
        state.ytTriedIds = new Set([candidates[0]]);
        state.ytUsedSecondarySearch = false;
        state.ytLastErrorAt = 0;
        setNotice('');
        try {
          yt.loadVideoById(candidates[0]);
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
    // Accurate Recap counter (0.5s ticks, commits once >= 15s actually listened)
    if (state.recapTrackId !== state.currentTrack.id) {
      flushRecapAccumulator();
      state.recapTrackId = state.currentTrack.id;
      state.recapAccSec = 0;
    }
    state.recapAccSec += 0.5;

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

  function flushRecapAccumulator() {
    if (!state.recapTrackId || state.recapAccSec < 15) {
      state.recapAccSec = 0;
      return;
    }
    const track = state.tracks.find((t) => t.id === state.recapTrackId) || state.currentTrack;
    if (track) {
      const now = new Date();
      state.playEvents.unshift({
        track_id: track.id,
        title: track.title,
        artist: track.artist,
        source: track.source || 'catalog',
        listened_ms: Math.round(state.recapAccSec * 1000),
        played_at: now.getTime(),
        hour_of_day: now.getHours(),
        weekday: now.getDay(),
      });
      state.playEvents = state.playEvents.slice(0, 500);
      saveJson(STORAGE_KEYS.playEvents, state.playEvents);
    }
    state.recapAccSec = 0;
  }

  function renderRecapView() {
    flushRecapAccumulator();
    const events = state.playEvents || [];
    const totalMs = events.reduce((s, e) => s + Number(e.listened_ms || 0), 0);
    const totalMin = Math.round(totalMs / 60000);

    const byTrack = new Map();
    const byArtist = new Map();
    const byPeriod = { Manhã: 0, Tarde: 0, Noite: 0, Madrugada: 0 };

    for (const ev of events) {
      const tk = ev.title || 'Sem título';
      const ak = ev.artist || 'Artista';
      const ms = Number(ev.listened_ms || 0);
      byTrack.set(tk, { title: tk, artist: ak, plays: (byTrack.get(tk)?.plays || 0) + 1, ms: (byTrack.get(tk)?.ms || 0) + ms });
      byArtist.set(ak, { artist: ak, plays: (byArtist.get(ak)?.plays || 0) + 1, ms: (byArtist.get(ak)?.ms || 0) + ms });
      const h = Number(ev.hour_of_day ?? 12);
      if (h >= 5 && h < 12) byPeriod.Manhã += 1;
      else if (h >= 12 && h < 18) byPeriod.Tarde += 1;
      else if (h >= 18 && h < 24) byPeriod.Noite += 1;
      else byPeriod.Madrugada += 1;
    }

    const topPeriod = Object.entries(byPeriod).sort((a, b) => b[1] - a[1])[0]?.[0] || 'Noite';
    const topTracks = [...byTrack.values()].sort((a, b) => b.ms - a.ms).slice(0, 5);
    const topArtists = [...byArtist.values()].sort((a, b) => b.ms - a.ms).slice(0, 5);

    document.getElementById('recap-stats-grid').innerHTML = `
      <div class="recap-stat-card"><strong>${totalMin} min</strong><span>Tempo real ouvido</span></div>
      <div class="recap-stat-card"><strong>${events.length}</strong><span>Faixas contabilizadas</span></div>
      <div class="recap-stat-card"><strong>${byArtist.size}</strong><span>Artistas diferentes</span></div>
      <div class="recap-stat-card"><strong>${topPeriod}</strong><span>Seu horário favorito</span></div>`;

    document.getElementById('recap-top-tracks').innerHTML = topTracks.length === 0
      ? '<p class="muted sm">Ouça algumas músicas por pelo menos 15 segundos para montar seu Recap.</p>'
      : topTracks.map((t, i) => `
          <div class="recap-rank-row">
            <span><strong>#${i + 1}</strong> ${esc(t.title)} <span class="muted xs">(${esc(t.artist)})</span></span>
            <span class="muted xs">${t.plays}x</span>
          </div>`).join('');

    document.getElementById('recap-top-artists').innerHTML = topArtists.length === 0
      ? '<p class="muted sm">Nenhum artista contabilizado ainda.</p>'
      : topArtists.map((a, i) => `
          <div class="recap-rank-row">
            <span><strong>#${i + 1}</strong> ${esc(a.artist)}</span>
            <span class="muted xs">${Math.max(1, Math.round(a.ms / 60000))} min</span>
          </div>`).join('');
  }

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
      if (lines[i].timeMs <= posMs) active = i;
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
        coverImageUrl: (typeof p.cover_image_path === 'string' && (p.cover_image_path.startsWith('data:image/') || p.cover_image_path.startsWith('http')))
          ? p.cover_image_path
          : null,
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
      if (Array.isArray(data.playEvents) && data.playEvents.length > 0) {
        state.playEvents = data.playEvents;
        saveJson(STORAGE_KEYS.playEvents, state.playEvents);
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
            cover_image_path: p.coverImageUrl || null,
            created_at: p.createdAt || Date.now(),
            sort_order: idx,
            track_ids: p.trackIds || [],
          })),
          playEvents: state.playEvents.slice(0, 500),
        }),
      });
      if (!silent) toast('Backup salvo na nuvem.');
    } catch {}
  }

  // --- RENDER TRACK ROW ---
  function renderTrackList(container, tracks, { playlistId = null, reorderMode = false } = {}) {
    if (!tracks || tracks.length === 0) {
      container.innerHTML = '<div class="empty-card">Nenhuma música por aqui ainda.</div>';
      return;
    }
    container.innerHTML = tracks.map((t, idx) => {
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
            ${reorderMode && playlistId ? `
              <button type="button" class="icon-btn sm" data-action="move-up" ${idx === 0 ? 'disabled' : ''} aria-label="Mover para cima">${ICONS.arrowUp}</button>
              <button type="button" class="icon-btn sm" data-action="move-down" ${idx === tracks.length - 1 ? 'disabled' : ''} aria-label="Mover para baixo">${ICONS.arrowDown}</button>
              <button type="button" class="icon-btn sm" data-action="remove" aria-label="Remover da playlist" title="Remover da playlist">${ICONS.minus}</button>
            ` : `
              <button type="button" class="icon-btn sm ${liked ? 'is-active' : ''}" data-action="like" aria-label="Curtir">${liked ? ICONS.heartFilled : ICONS.heart}</button>
              ${playlistId
                ? `<button type="button" class="icon-btn sm" data-action="remove" aria-label="Remover da playlist" title="Remover da playlist">${ICONS.minus}</button>`
                : `<button type="button" class="icon-btn sm" data-action="addpl" aria-label="Adicionar à playlist" title="Adicionar à playlist">${ICONS.plus}</button>`
              }
            `}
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
          else if (act === 'move-up' && playlistId) moveTrackInPlaylist(playlistId, idx, idx - 1);
          else if (act === 'move-down' && playlistId) moveTrackInPlaylist(playlistId, idx, idx + 1);
          return;
        }
        playTrack(track, tracks);
      });
    });
  }

  function moveTrackInPlaylist(playlistId, fromIdx, toIdx) {
    const pl = state.playlists.find((p) => p.id === playlistId);
    if (!pl || !Array.isArray(pl.trackIds)) return;
    if (toIdx < 0 || toIdx >= pl.trackIds.length) return;
    const [moved] = pl.trackIds.splice(fromIdx, 1);
    pl.trackIds.splice(toIdx, 0, moved);
    saveJson(STORAGE_KEYS.playlists, state.playlists);
    renderHome();
    renderLibrary();
    scheduleCloudUpload();
    requestAnimationFrame(() => {
      const movedRow = document.querySelector(`#pl-detail-tracks .track-row[data-track-id="${CSS.escape(moved)}"]`);
      if (movedRow) {
        movedRow.scrollIntoView({ block: 'center', behavior: 'smooth' });
      }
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
        const imgUrl = pl.coverImageUrl || (firstTrack && firstTrack.artworkUrl) || '';
        const cover = imgUrl
          ? `<img src="${esc(imgUrl)}" alt="" loading="lazy" />`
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
      <div class="artist-circle-card" data-artist-id="${esc(a.id || '')}" data-artist-name="${esc(a.name)}">
        <img src="${esc(a.pictureUrl || '/assets/zynk_icon.png')}" alt="" loading="lazy" />
        <span>${esc(a.name)}</span>
      </div>`).join('');
    row.querySelectorAll('[data-artist-name]').forEach((card) => {
      card.addEventListener('click', () => {
        openArtistProfile({ id: card.dataset.artistId, name: card.dataset.artistName });
      });
    });
  }

  function formatFans(num) {
    const n = Number(num || 0);
    if (!n) return '';
    if (n >= 1000000) return `${(n / 1000000).toFixed(1).replace('.', ',')} mi fãs`;
    if (n >= 1000) return `${Math.round(n / 1000)} mil fãs`;
    return `${n} fãs`;
  }

  function toggleFollowArtist(artistKey, artistName) {
    if (state.followedArtists.has(artistKey)) {
      state.followedArtists.delete(artistKey);
      toast(`Você deixou de seguir ${artistName}.`);
    } else {
      state.followedArtists.add(artistKey);
      toast(`Seguindo ${artistName}.`);
    }
    saveJson(STORAGE_KEYS.followedArtists, [...state.followedArtists]);
  }

  async function openArtistProfile({ id = '', name = '' } = {}) {
    if (!id && !name) return;
    if (state.activeTab !== 'artist') {
      state.previousTab = state.activeTab;
    }
    closeNowSheet();
    switchTab('artist');

    const loadingEl = document.getElementById('artist-profile-loading');
    const contentEl = document.getElementById('artist-profile-content');
    loadingEl.hidden = false;
    loadingEl.textContent = `Carregando ${name || 'artista'}...`;
    contentEl.hidden = true;

    try {
      const endpoint = id
        ? `/api/artist/${encodeURIComponent(id)}`
        : `/api/artist-by-name?name=${encodeURIComponent(name)}`;
      const resp = await fetch(endpoint);
      if (!resp.ok) throw new Error();
      const data = await resp.json();
      const artist = data.artist || { id: id || name, name: name || 'Artista' };
      const topTracks = data.topTracks || [];
      const albums = data.albums || [];
      const related = data.relatedArtists || [];

      const artistKey = String(artist.id || artist.name).toLowerCase();
      const isFollowing = state.followedArtists.has(artistKey);
      const banner = artist.bannerUrl || artist.pictureUrl || '/assets/zynk_icon.png';
      const avatar = artist.pictureUrl || '/assets/zynk_icon.png';
      const fansText = formatFans(artist.fans);

      const heroEl = document.getElementById('artist-hero');
      heroEl.innerHTML = `
        <img class="artist-hero-bg" src="${esc(banner)}" alt="" />
        <div class="artist-hero-scrim"></div>
        <div class="artist-hero-inner">
          <div class="artist-hero-top">
            <img class="artist-hero-avatar" src="${esc(avatar)}" alt="" />
            <div class="artist-hero-meta">
              <p class="eyebrow">ARTISTA</p>
              <h1>${esc(artist.name)}</h1>
              ${fansText ? `<p class="muted sm">${esc(fansText)}</p>` : ''}
            </div>
          </div>
          <div class="row-gap">
            <button type="button" class="pill-btn primary sm" id="artist-play-btn">${ICONS.play}<span>Tocar</span></button>
            <button type="button" class="pill-btn secondary sm" id="artist-shuffle-btn">${ICONS.shuffle}<span>Aleatório</span></button>
            <button type="button" class="pill-btn ${isFollowing ? 'primary' : 'secondary'} sm" id="artist-follow-btn">${isFollowing ? 'Seguindo' : 'Seguir'}</button>
          </div>
        </div>`;

      document.getElementById('artist-play-btn').addEventListener('click', () => {
        if (topTracks.length > 0) playTrack(topTracks[0], topTracks);
      });
      document.getElementById('artist-shuffle-btn').addEventListener('click', () => {
        if (topTracks.length === 0) return;
        const shuffled = [...topTracks].sort(() => Math.random() - 0.5);
        playTrack(shuffled[0], shuffled);
      });
      const followBtn = document.getElementById('artist-follow-btn');
      followBtn.addEventListener('click', () => {
        toggleFollowArtist(artistKey, artist.name);
        const nowF = state.followedArtists.has(artistKey);
        followBtn.textContent = nowF ? 'Seguindo' : 'Seguir';
        followBtn.className = `pill-btn ${nowF ? 'primary' : 'secondary'} sm`;
      });

      renderTrackList(document.getElementById('artist-top-tracks'), topTracks);

      const albumsBlock = document.getElementById('artist-albums-block');
      const albumsRow = document.getElementById('artist-albums-row');
      if (albums.length > 0) {
        albumsBlock.hidden = false;
        albumsRow.innerHTML = albums.map((al) => `
          <div class="album-card">
            <img src="${esc(al.coverUrl || avatar)}" alt="" loading="lazy" />
            <strong>${esc(al.title)}</strong>
            <span class="album-meta">${esc(al.releaseYear || '')}${al.recordType ? ` &middot; ${esc(al.recordType)}` : ''}</span>
          </div>`).join('');
      } else {
        albumsBlock.hidden = true;
      }

      const relBlock = document.getElementById('artist-related-block');
      const relRow = document.getElementById('artist-related-row');
      if (related.length > 0) {
        relBlock.hidden = false;
        relRow.innerHTML = related.map((ra) => `
          <div class="artist-circle-card" data-rel-id="${esc(ra.id || '')}" data-rel-name="${esc(ra.name)}">
            <img src="${esc(ra.pictureUrl || '/assets/zynk_icon.png')}" alt="" loading="lazy" />
            <span>${esc(ra.name)}</span>
          </div>`).join('');
        relRow.querySelectorAll('[data-rel-name]').forEach((el) => {
          el.addEventListener('click', () => {
            openArtistProfile({ id: el.dataset.relId, name: el.dataset.relName });
          });
        });
      } else {
        relBlock.hidden = true;
      }

      loadingEl.hidden = true;
      contentEl.hidden = false;
    } catch {
      loadingEl.textContent = 'Não foi possível carregar o perfil deste artista agora.';
    }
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
  function normalizeHistoryEntry(item) {
    if (typeof item === 'string') {
      return { query: item, label: item, imageUrl: '/assets/zynk_icon.png', type: 'track', artistId: '' };
    }
    return {
      query: item.query || item.label || '',
      label: item.label || item.query || '',
      imageUrl: item.imageUrl || '/assets/zynk_icon.png',
      type: item.type === 'artist' ? 'artist' : 'track',
      artistId: item.artistId || '',
    };
  }

  function saveSearchHistoryEntry(entry) {
    const norm = normalizeHistoryEntry(entry);
    if (!norm.label) return;
    const key = norm.label.toLowerCase();
    const list = state.searchHistory.map(normalizeHistoryEntry).filter((x) => x.label.toLowerCase() !== key && x.query.toLowerCase() !== norm.query.toLowerCase());
    state.searchHistory = [norm, ...list].slice(0, 10);
    saveJson(STORAGE_KEYS.history, state.searchHistory);
    renderSearchHistory();
  }

  let isHydratingHistory = false;
  async function hydrateMissingSearchHistoryImages() {
    if (isHydratingHistory) return;
    const items = (state.searchHistory || []).map(normalizeHistoryEntry);
    const missing = items.filter((x) => x.query && (!x.imageUrl || x.imageUrl === '/assets/zynk_icon.png'));
    if (missing.length === 0) return;
    isHydratingHistory = true;
    let changed = false;
    for (const item of missing) {
      try {
        const resp = await fetch(`/api/suggest?q=${encodeURIComponent(item.query)}`);
        if (!resp.ok) continue;
        const data = await resp.json();
        const artist = (data.artists || [])[0];
        const track = (data.tracks || [])[0];
        if (artist && artist.pictureUrl) {
          item.label = artist.name || item.label;
          item.imageUrl = artist.pictureUrl;
          item.type = 'artist';
          item.artistId = artist.id || '';
          changed = true;
        } else if (track && track.artworkUrl) {
          item.imageUrl = track.artworkUrl;
          item.type = 'track';
          changed = true;
        }
      } catch {}
    }
    if (changed) {
      state.searchHistory = items;
      saveJson(STORAGE_KEYS.history, state.searchHistory);
      renderSearchHistory();
    }
    isHydratingHistory = false;
  }

  function renderSearchHistory() {
    const block = document.getElementById('search-history-block');
    const wrap = document.getElementById('search-history-chips');
    const items = (state.searchHistory || []).map(normalizeHistoryEntry).filter((x) => x.label);
    if (items.length === 0) {
      block.hidden = true;
      return;
    }
    block.hidden = false;
    wrap.innerHTML = items.map((item, idx) => `
      <div class="chip" data-hist-idx="${idx}" role="button" tabindex="0">
        <img class="chip-thumb ${item.type === 'artist' ? 'is-artist' : 'is-track'}" src="${esc(item.imageUrl)}" alt="" loading="lazy" />
        <span class="chip-label">${esc(item.label)}</span>
        <button type="button" class="chip-remove" data-hist-del="${idx}" aria-label="Remover">${ICONS.closeSm}</button>
      </div>`).join('');

    wrap.querySelectorAll('[data-hist-idx]').forEach((el) => {
      const idx = Number(el.dataset.histIdx);
      const item = items[idx];
      el.addEventListener('click', (e) => {
        const del = e.target.closest('[data-hist-del]');
        if (del) {
          e.stopPropagation();
          items.splice(idx, 1);
          state.searchHistory = items;
          saveJson(STORAGE_KEYS.history, state.searchHistory);
          renderSearchHistory();
          return;
        }
        if (item.type === 'artist' && item.artistId) {
          openArtistProfile({ id: item.artistId, name: item.label });
        } else {
          document.getElementById('search-input').value = item.query;
          document.getElementById('search-clear-btn').hidden = false;
          runSearch(item.query);
        }
      });
    });
  }

  async function runSearch(query) {
    const q = (query || '').trim();
    if (!q) return;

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

      if (data.topArtist && data.topArtist.name) {
        saveSearchHistoryEntry({
          query: q,
          label: data.topArtist.name,
          imageUrl: data.topArtist.pictureUrl || (tracks[0] && tracks[0].artworkUrl) || '/assets/zynk_icon.png',
          type: 'artist',
          artistId: data.topArtist.id || '',
        });
      } else if (tracks.length > 0) {
        saveSearchHistoryEntry({
          query: q,
          label: tracks[0].title || q,
          imageUrl: tracks[0].artworkUrl || '/assets/zynk_icon.png',
          type: 'track',
        });
      } else {
        saveSearchHistoryEntry({ query: q, label: q, imageUrl: '/assets/zynk_icon.png', type: 'track' });
      }

      status.hidden = tracks.length > 0;
      if (tracks.length === 0) {
        status.textContent = `Nenhum resultado encontrado para "${q}".`;
        return;
      }

      if (data.topArtist) {
        topArtistEl.hidden = false;
        topArtistEl.innerHTML = `
          <div class="artist-spotlight" id="search-top-artist-card" style="cursor:pointer">
            <img src="${esc(data.topArtist.pictureUrl || '/assets/zynk_icon.png')}" alt="" />
            <div style="flex:1;min-width:0">
              <p class="eyebrow">ARTISTA</p>
              <h3>${esc(data.topArtist.name)}</h3>
              <p class="muted xs">Toque para abrir o perfil completo</p>
            </div>
          </div>`;
        document.getElementById('search-top-artist-card').addEventListener('click', () => {
          openArtistProfile({ id: data.topArtist.id || '', name: data.topArtist.name });
        });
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
    if (state.openCollabCode) {
      const cpl = state.collabPlaylists.find((p) => p.code === state.openCollabCode);
      if (cpl) {
        renderCollabPlaylistDetail(cpl);
        return;
      }
      state.openCollabCode = null;
    }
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
    document.getElementById('lib-collab-panel').hidden = state.libTab !== 'collab';
    document.getElementById('lib-liked-panel').hidden = state.libTab !== 'liked';
    document.getElementById('lib-all-panel').hidden = state.libTab !== 'all';
    if (state.libTab === 'collab') renderCollabList();

    const grid = document.getElementById('lib-playlists-grid');
    const reorderBtn = document.getElementById('reorder-playlists-btn');
    reorderBtn.hidden = !(state.libTab === 'playlists' && state.playlists.length > 0);
    reorderBtn.classList.toggle('is-active', state.reorderingPlaylists);
    reorderBtn.textContent = state.reorderingPlaylists ? 'Concluir ordem' : 'Reordenar';

    if (state.playlists.length === 0) {
      grid.className = 'playlist-grid';
      grid.innerHTML = '<div class="empty-card" style="grid-column:1/-1">Crie sua primeira playlist, importe por link ou entre com Google para sincronizar do PC e Android.</div>';
    } else if (state.reorderingPlaylists) {
      grid.className = 'card-stack';
      grid.innerHTML = state.playlists.map((pl, idx) => `
        <div class="pl-order-row">
          <div style="min-width:0;flex:1">
            <strong>${esc(pl.name)}</strong>
            <p class="muted xs">${(pl.trackIds || []).length} músicas</p>
          </div>
          <div class="row-gap">
            <button type="button" class="icon-btn sm" data-pl-move="up" data-idx="${idx}" ${idx === 0 ? 'disabled' : ''} aria-label="Subir">${ICONS.arrowUp}</button>
            <button type="button" class="icon-btn sm" data-pl-move="down" data-idx="${idx}" ${idx === state.playlists.length - 1 ? 'disabled' : ''} aria-label="Descer">${ICONS.arrowDown}</button>
          </div>
        </div>`).join('');
      grid.querySelectorAll('[data-pl-move]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const idx = Number(btn.dataset.idx);
          const next = btn.dataset.plMove === 'up' ? idx - 1 : idx + 1;
          if (next < 0 || next >= state.playlists.length) return;
          const [item] = state.playlists.splice(idx, 1);
          state.playlists.splice(next, 0, item);
          saveJson(STORAGE_KEYS.playlists, state.playlists);
          renderHome();
          renderLibrary();
          scheduleCloudUpload();
        });
      });
    } else {
      grid.className = 'playlist-grid';
      grid.innerHTML = state.playlists.map((pl) => {
        const list = tracksForPlaylist(pl);
        const imgUrl = pl.coverImageUrl || (list[0] && list[0].artworkUrl) || '';
        const cover = imgUrl
          ? `<img src="${esc(imgUrl)}" alt="" loading="lazy" />`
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
    state.reorderingPlaylistTracks = false;
    renderLibrary();
  }

  function compressImageToDataUrl(file, maxSize = 320, quality = 0.78) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onerror = reject;
      reader.onload = () => {
        const img = new Image();
        img.onerror = reject;
        img.onload = () => {
          const scale = Math.min(1, maxSize / Math.max(img.width, img.height));
          const w = Math.max(1, Math.round(img.width * scale));
          const h = Math.max(1, Math.round(img.height * scale));
          const canvas = document.createElement('canvas');
          canvas.width = w;
          canvas.height = h;
          const ctx = canvas.getContext('2d');
          ctx.drawImage(img, 0, 0, w, h);
          resolve(canvas.toDataURL('image/jpeg', quality));
        };
        img.src = String(reader.result || '');
      };
      reader.readAsDataURL(file);
    });
  }

  function renderPlaylistDetail(pl) {
    document.getElementById('library-overview').hidden = true;
    document.getElementById('playlist-detail-view').hidden = false;
    const list = tracksForPlaylist(pl);
    const coverImgUrl = pl.coverImageUrl || (list[0] && list[0].artworkUrl) || '';
    const coverMarkup = coverImgUrl
      ? `<img src="${esc(coverImgUrl)}" alt="" style="width:76px;height:76px;border-radius:14px;object-fit:cover;flex-shrink:0" />`
      : `<div style="width:76px;height:76px;border-radius:14px;background:linear-gradient(135deg,var(--accent),var(--accent-2));display:flex;align-items:center;justify-content:center;font-size:28px;font-weight:800;color:#fff;flex-shrink:0">${esc((pl.name || 'P')[0].toUpperCase())}</div>`;
    const hero = document.getElementById('playlist-detail-hero');
    hero.innerHTML = `
      <div style="display:flex;align-items:center;gap:14px">
        ${coverMarkup}
        <div style="min-width:0;flex:1">
          <p class="eyebrow">PLAYLIST</p>
          <h1 style="word-break:break-word">${esc(pl.name)}</h1>
          <p class="muted sm">${list.length} músicas</p>
        </div>
      </div>
      <input type="file" id="pl-cover-input" accept="image/*" hidden />
      <div class="row-gap">
        <button type="button" class="pill-btn primary sm" id="pl-play-btn">${ICONS.play}<span>Tocar</span></button>
        <button type="button" class="pill-btn secondary sm" id="pl-shuffle-btn">${ICONS.shuffle}<span>Aleatório</span></button>
        ${list.length > 1 ? `<button type="button" class="pill-btn ${state.reorderingPlaylistTracks ? 'primary' : 'secondary'} sm" id="pl-reorder-btn">${state.reorderingPlaylistTracks ? 'Concluir ordem' : 'Reordenar'}</button>` : ''}
        <button type="button" class="pill-btn secondary sm" id="pl-cover-btn">Alterar capa</button>
        ${pl.coverImageUrl ? '<button type="button" class="pill-btn secondary sm" id="pl-clear-cover-btn">Capa padrão</button>' : ''}
        <button type="button" class="pill-btn secondary sm" id="pl-rename-btn">Renomear</button>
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
    const plCoverInput = document.getElementById('pl-cover-input');
    document.getElementById('pl-cover-btn').addEventListener('click', () => plCoverInput.click());
    plCoverInput.addEventListener('change', async () => {
      const file = plCoverInput.files && plCoverInput.files[0];
      if (!file) return;
      try {
        const dataUrl = await compressImageToDataUrl(file, 320, 0.78);
        pl.coverImageUrl = dataUrl;
        saveJson(STORAGE_KEYS.playlists, state.playlists);
        renderHome();
        renderLibrary();
        scheduleCloudUpload();
        toast('Capa da playlist atualizada.');
      } catch {
        toast('Não foi possível ler esta imagem.');
      }
    });
    const clearCoverBtn = document.getElementById('pl-clear-cover-btn');
    if (clearCoverBtn) {
      clearCoverBtn.addEventListener('click', () => {
        pl.coverImageUrl = null;
        saveJson(STORAGE_KEYS.playlists, state.playlists);
        renderHome();
        renderLibrary();
        scheduleCloudUpload();
        toast('Capa restaurada para a 1ª música.');
      });
    }
    const plReorderBtn = document.getElementById('pl-reorder-btn');
    if (plReorderBtn) {
      plReorderBtn.addEventListener('click', () => {
        state.reorderingPlaylistTracks = !state.reorderingPlaylistTracks;
        renderPlaylistDetail(pl);
      });
    }
    document.getElementById('pl-rename-btn').addEventListener('click', () => {
      const nextName = window.prompt('Novo nome da playlist:', pl.name);
      if (!nextName || !nextName.trim()) return;
      pl.name = nextName.trim();
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      renderHome();
      renderLibrary();
      scheduleCloudUpload();
      toast('Playlist renomeada.');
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

    renderTrackList(document.getElementById('playlist-detail-tracks'), list, {
      playlistId: pl.id,
      reorderMode: state.reorderingPlaylistTracks,
    });
  }

  async function importPlaylistPrompt() {
    const url = window.prompt('Cole o link da playlist do YouTube ou Spotify:');
    if (!url || !url.trim()) return;
    toast('Importando playlist...');
    try {
      const resp = await fetch('/api/import-playlist', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: url.trim() }),
      });
      const data = await resp.json();
      if (!resp.ok || !Array.isArray(data.tracks) || data.tracks.length === 0) {
        throw new Error(data.error || 'Nenhuma música encontrada nessa playlist.');
      }
      for (const t of data.tracks) upsertTrackLocal(t);
      const pl = {
        id: `pl_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
        name: data.name || 'Playlist Importada',
        description: data.description || '',
        coverColorValue: 0xFF00E5FF,
        trackIds: data.tracks.map((t) => t.id),
        createdAt: Date.now(),
        sortOrder: 0,
      };
      state.playlists.unshift(pl);
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      renderHome();
      openPlaylist(pl.id);
      scheduleCloudUpload();
      toast(`"${pl.name}" importada com ${pl.trackIds.length} músicas.`);
    } catch (err) {
      toast(err.message || 'Erro ao importar playlist.');
    }
  }

  function fileToBase64(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const res = String(reader.result || '');
        const idx = res.indexOf(',');
        resolve(idx >= 0 ? res.slice(idx + 1) : res);
      };
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
  }

  async function loadMyCreatorTracks() {
    const box = document.getElementById('creator-my-tracks');
    if (!state.user) {
      box.innerHTML = '<div class="empty-card">Entre com sua conta Google para publicar e gerenciar suas músicas.</div>';
      return;
    }
    box.innerHTML = '<div class="empty-card">Carregando suas músicas...</div>';
    try {
      const resp = await fetch(`/api/creators/tracks?creatorId=${encodeURIComponent(state.user.id)}`);
      const data = await resp.json();
      const tracks = data.tracks || [];
      if (tracks.length === 0) {
        box.innerHTML = '<div class="empty-card">Você ainda não publicou nenhuma música.</div>';
        return;
      }
      box.innerHTML = tracks.map((t) => `
        <div class="track-row" data-my-ct="${esc(t.id)}">
          <img class="track-art" src="${esc(artworkFor(t))}" alt="" />
          <div class="track-meta">
            <span class="track-title">${esc(t.title)}</span>
            <span class="track-artist">${esc(t.genre || 'Independente')}</span>
          </div>
          <button type="button" class="icon-btn sm" data-del-ct="${esc(t.id)}" aria-label="Excluir">${ICONS.trash}</button>
        </div>`).join('');
      box.querySelectorAll('[data-my-ct]').forEach((row, idx) => {
        row.addEventListener('click', (e) => {
          const del = e.target.closest('[data-del-ct]');
          if (del) {
            e.stopPropagation();
            fetch(`/api/creators/tracks/${encodeURIComponent(del.dataset.delCt)}?creatorId=${encodeURIComponent(state.user.id)}`, { method: 'DELETE' })
              .then(() => { toast('Música removida.'); loadMyCreatorTracks(); loadCreatorTracks(); });
            return;
          }
          playTrack(tracks[idx], tracks);
        });
      });
    } catch {
      box.innerHTML = '<div class="empty-card">Erro ao carregar suas músicas.</div>';
    }
  }

  async function publishCreatorTrack(e) {
    e.preventDefault();
    if (!state.user) return toast('Entre com Google para publicar músicas.');
    const title = document.getElementById('creator-title-input').value.trim();
    const genre = document.getElementById('creator-genre-select').value;
    const link = document.getElementById('creator-link-input').value.trim();
    const lyrics = document.getElementById('creator-lyrics-input').value.trim();
    const audioFile = document.getElementById('creator-audio-file').files[0];
    const coverFile = document.getElementById('creator-cover-file').files[0];

    if (!title) return toast('Digite o nome da música.');
    if (!audioFile && !link) return toast('Envie um arquivo de áudio ou cole o link do YouTube.');
    if (audioFile && audioFile.size > 14 * 1024 * 1024) return toast('Áudio maior que 14 MB.');
    if (coverFile && coverFile.size > 4 * 1024 * 1024) return toast('Capa maior que 4 MB.');

    const btn = document.getElementById('creator-submit-btn');
    btn.disabled = true;
    btn.textContent = 'Publicando...';
    try {
      const audioBase64 = audioFile ? await fileToBase64(audioFile) : null;
      const audioExt = audioFile ? (audioFile.name.split('.').pop() || 'mp3') : null;
      const artworkBase64 = coverFile ? await fileToBase64(coverFile) : null;
      const artworkExt = coverFile ? (coverFile.name.split('.').pop() || 'jpg') : null;

      const resp = await fetch('/api/creators/tracks', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          creatorId: state.user.id,
          creatorName: state.user.displayName,
          creatorPhotoUrl: state.user.photoUrl,
          title,
          genre,
          audioBase64,
          audioExt,
          audioUrl: link,
          artworkUrl: state.user.photoUrl,
          artworkBase64,
          artworkExt,
          lyrics,
        }),
      });
      const data = await resp.json();
      if (!resp.ok) throw new Error(data.error || 'Erro ao publicar.');
      document.getElementById('creator-publish-form').reset();
      toast('Música publicada no Zynk Music.');
      loadMyCreatorTracks();
      loadCreatorTracks();
    } catch (err) {
      toast(err.message || 'Falha ao publicar.');
    } finally {
      btn.disabled = false;
      btn.textContent = 'Publicar no Zynk Music';
    }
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
    if (state.playlists.length === 0 && state.collabPlaylists.length === 0) {
      listEl.innerHTML = '<div class="empty-card">Você ainda não tem playlists. Crie uma na aba Biblioteca.</div>';
    } else {
      const personalHtml = state.playlists.map((pl) => `
        <button type="button" class="pill-btn secondary full" data-add-pl-id="${esc(pl.id)}">
          ${ICONS.plus}<span>${esc(pl.name)} (${(pl.trackIds || []).length})</span>
        </button>`).join('');
      const collabHtml = state.collabPlaylists.length > 0
        ? `<p class="eyebrow" style="margin-top:8px">COLABORATIVAS</p>` + state.collabPlaylists.map((cpl) => `
            <button type="button" class="pill-btn secondary full" data-add-collab-code="${esc(cpl.code)}">
              ${ICONS.plus}<span>${esc(cpl.name)} (${esc(cpl.code)})</span>
            </button>`).join('')
        : '';
      listEl.innerHTML = personalHtml + collabHtml;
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
      listEl.querySelectorAll('[data-add-collab-code]').forEach((btn) => {
        btn.addEventListener('click', async () => {
          const code = btn.dataset.addCollabCode;
          if (state.pendingPlaylistTrack) {
            await addTrackToCollab(code, state.pendingPlaylistTrack);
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

  // --- v1.4.0: FRIENDS LISTENING NOW + COLLAB PLAYLISTS + SHARE LINK ---
  async function reportNowPlayingActivity(track, isPlaying) {
    if (!state.user) return;
    try {
      await fetch('/api/social/now-playing', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          userId: state.user.id,
          displayName: state.user.displayName,
          photoUrl: state.user.photoUrl,
          isVisible: state.shareActivity,
          isPlaying: Boolean(isPlaying),
          track: (state.shareActivity && track) ? track : null,
        }),
      });
    } catch {}
  }

  async function refreshFriendsActivity() {
    const box = document.getElementById('friends-activity-list');
    if (!state.user) {
      box.innerHTML = '<p class="muted sm">Entre com Google para ver o que seus amigos estão ouvindo.</p>';
      return;
    }
    try {
      const resp = await fetch(`/api/social/friends-activity?viewerId=${encodeURIComponent(state.user.id)}`);
      if (!resp.ok) return;
      const data = await resp.json();
      state.friendsActivity = data.activities || [];
      if (state.friendsActivity.length === 0) {
        box.innerHTML = '<p class="muted sm">Nenhum amigo que você segue está ouvindo música agora.</p>';
        return;
      }
      box.innerHTML = state.friendsActivity.map((act, idx) => `
        <div class="social-row">
          <div style="min-width:0;flex:1">
            <strong>${esc(act.displayName)}</strong>
            <p class="muted xs" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(act.track?.title || '')} — ${esc(act.track?.artist || '')}</p>
          </div>
          <button type="button" class="pill-btn primary sm" data-play-friend-idx="${idx}">Ouvir</button>
        </div>`).join('');
      box.querySelectorAll('[data-play-friend-idx]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const act = state.friendsActivity[Number(btn.dataset.playFriendIdx)];
          if (act && act.track) playTrack(act.track);
        });
      });
    } catch {}
  }

  async function loadCollabPlaylists() {
    if (!state.user) {
      state.collabPlaylists = [];
      return;
    }
    try {
      const resp = await fetch(`/api/collab-playlists?userId=${encodeURIComponent(state.user.id)}`);
      if (!resp.ok) return;
      const data = await resp.json();
      state.collabPlaylists = data.playlists || [];
      if (state.libTab === 'collab' || state.openCollabCode) renderLibrary();
    } catch {}
  }

  function renderCollabList() {
    const box = document.getElementById('lib-collab-list');
    if (!state.user) {
      box.innerHTML = '<div class="empty-card">Entre com sua conta Google para criar ou participar de playlists colaborativas.</div>';
      return;
    }
    if (state.collabPlaylists.length === 0) {
      box.innerHTML = '<div class="empty-card">Nenhuma playlist colaborativa ainda. Crie uma acima ou entre com um código COLLAB.</div>';
      return;
    }
    box.innerHTML = state.collabPlaylists.map((cpl) => {
      const thumb = cpl.coverImageUrl || ((cpl.tracks && cpl.tracks[0]) ? artworkFor(cpl.tracks[0]) : '/assets/zynk_icon.png');
      return `
      <div class="pl-order-row" data-open-collab="${esc(cpl.code)}" style="cursor:pointer">
        <img src="${esc(thumb)}" alt="" style="width:46px;height:46px;border-radius:10px;object-fit:cover;flex-shrink:0" />
        <div style="min-width:0;flex:1">
          <strong>${esc(cpl.name)}</strong>
          <p class="muted xs">${esc(cpl.code)} &middot; ${(cpl.tracks || []).length} músicas &middot; ${(cpl.memberIds || []).length} participante(s)</p>
        </div>
        <button type="button" class="pill-btn secondary sm" data-copy-collab="${esc(cpl.code)}">Copiar</button>
      </div>`;
    }).join('');
    box.querySelectorAll('[data-open-collab]').forEach((row) => {
      row.addEventListener('click', (e) => {
        const cp = e.target.closest('[data-copy-collab]');
        if (cp) {
          e.stopPropagation();
          navigator.clipboard?.writeText(cp.dataset.copyCollab).catch(() => {});
          toast(`Código ${cp.dataset.copyCollab} copiado.`);
          return;
        }
        state.openCollabCode = row.dataset.openCollab;
        renderLibrary();
      });
    });
  }

  function renderCollabPlaylistDetail(cpl) {
    document.getElementById('library-overview').hidden = true;
    document.getElementById('playlist-detail-view').hidden = false;
    const list = cpl.tracks || [];
    const coverSrc = cpl.coverImageUrl || (list[0] ? artworkFor(list[0]) : '/assets/zynk_icon.png');
    const hero = document.getElementById('playlist-detail-hero');
    hero.innerHTML = `
      <div style="display:flex;align-items:center;gap:14px">
        <label class="pl-cover-picker" title="Trocar foto da playlist colaborativa" style="position:relative;cursor:pointer;flex-shrink:0">
          <img src="${esc(coverSrc)}" alt="" style="width:86px;height:86px;border-radius:14px;object-fit:cover;display:block" />
          <input type="file" accept="image/*" id="cpl-cover-input" hidden />
        </label>
        <div style="min-width:0;flex:1">
          <p class="eyebrow">COLABORATIVA &middot; ${esc(cpl.code)}</p>
          <h1>${esc(cpl.name)}</h1>
          <p class="muted sm">Por ${esc(cpl.ownerName)} &middot; ${(cpl.memberIds || []).length} participante(s) &middot; ${list.length} músicas</p>
        </div>
      </div>
      <div class="row-gap">
        <button type="button" class="pill-btn primary sm" id="cpl-play-btn">${ICONS.play}<span>Tocar</span></button>
        <button type="button" class="pill-btn secondary sm" id="cpl-photo-btn">Trocar foto</button>
        <button type="button" class="pill-btn secondary sm" id="cpl-copy-btn">Copiar ${esc(cpl.code)}</button>
        <button type="button" class="pill-btn danger sm" id="cpl-leave-btn">Sair / Excluir</button>
      </div>`;
    const cplCoverInput = document.getElementById('cpl-cover-input');
    document.getElementById('cpl-photo-btn').addEventListener('click', () => cplCoverInput.click());
    cplCoverInput.addEventListener('change', async () => {
      const file = cplCoverInput.files && cplCoverInput.files[0];
      if (!file) return;
      try {
        const dataUrl = await compressImageFileToDataUrl(file, 360);
        const resp = await fetch(`/api/collab-playlists/${encodeURIComponent(cpl.code)}/meta`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            userId: state.user?.id || '',
            coverImageBase64: dataUrl,
            coverExt: 'jpg',
          }),
        });
        if (resp.ok) {
          await loadCollabPlaylists();
          renderLibrary();
          toast('Foto da playlist colaborativa atualizada.');
        }
      } catch {
        toast('Não foi possível salvar a foto.');
      }
    });
    document.getElementById('cpl-play-btn').addEventListener('click', () => {
      if (list.length > 0) playTrack(list[0], list);
    });
    document.getElementById('cpl-copy-btn').addEventListener('click', () => {
      navigator.clipboard?.writeText(cpl.code).catch(() => {});
      toast(`Código ${cpl.code} copiado.`);
    });
    document.getElementById('cpl-leave-btn').addEventListener('click', async () => {
      if (!state.user) return;
      await fetch(`/api/collab-playlists/${encodeURIComponent(cpl.code)}?userId=${encodeURIComponent(state.user.id)}`, { method: 'DELETE' }).catch(() => {});
      state.openCollabCode = null;
      await loadCollabPlaylists();
      renderLibrary();
      toast('Você saiu da playlist colaborativa.');
    });

    const tracksEl = document.getElementById('playlist-detail-tracks');
    if (list.length === 0) {
      tracksEl.innerHTML = '<div class="empty-card">Ainda sem músicas. Use o botão + em qualquer música para adicionar aqui.</div>';
      return;
    }
    tracksEl.innerHTML = list.map((t) => `
      <div class="track-row" data-cpl-tid="${esc(t.id)}">
        <img class="track-art" src="${esc(artworkFor(t))}" alt="" loading="lazy" />
        <div class="track-meta">
          <span class="track-title">${esc(t.title)}</span>
          <span class="track-artist">${esc(t.artist)}</span>
        </div>
        <button type="button" class="icon-btn sm" data-cpl-rm="${esc(t.id)}" aria-label="Remover">${ICONS.minus}</button>
      </div>`).join('');
    tracksEl.querySelectorAll('[data-cpl-tid]').forEach((row, idx) => {
      row.addEventListener('click', async (e) => {
        const rm = e.target.closest('[data-cpl-rm]');
        if (rm && state.user) {
          e.stopPropagation();
          const resp = await fetch(`/api/collab-playlists/${encodeURIComponent(cpl.code)}/tracks`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ userId: state.user.id, action: 'remove', trackId: rm.dataset.cplRm }),
          });
          if (resp.ok) {
            await loadCollabPlaylists();
            toast('Música removida da colaborativa.');
          }
          return;
        }
        playTrack(list[idx], list);
      });
    });
  }

  async function addTrackToCollab(code, track) {
    if (!state.user) return toast('Entre com Google primeiro.');
    try {
      const resp = await fetch(`/api/collab-playlists/${encodeURIComponent(code)}/tracks`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ userId: state.user.id, action: 'add', track }),
      });
      if (resp.ok) {
        await loadCollabPlaylists();
        toast('Música adicionada na playlist colaborativa.');
      }
    } catch {}
  }

  async function shareCurrentTrack() {
    const t = state.currentTrack;
    if (!t) return;
    const url = new URL(`${window.location.origin}/app`);
    url.searchParams.set('playTitle', t.title || '');
    url.searchParams.set('playArtist', t.artist || '');
    if (t.artworkUrl) url.searchParams.set('playArt', t.artworkUrl);
    if (t.sourceUri) url.searchParams.set('playUri', t.sourceUri);
    url.searchParams.set('playId', t.id || '');
    const shareUrl = url.toString();
    if (navigator.share) {
      try {
        await navigator.share({ title: `${t.title} — ${t.artist}`, text: `Ouça ${t.title} no Zynk Music`, url: shareUrl });
        return;
      } catch {}
    }
    navigator.clipboard?.writeText(shareUrl).catch(() => {});
    toast('Link da música copiado para compartilhar.');
  }

  function handleSharedTrackFromUrl() {
    const params = new URLSearchParams(window.location.search);
    const title = params.get('playTitle');
    if (!title) return;
    const track = {
      id: params.get('playId') || `shared_${Date.now()}`,
      title,
      artist: params.get('playArtist') || 'Artista',
      album: 'Compartilhada',
      durationMs: 180000,
      source: 'catalog',
      sourceUri: params.get('playUri') || '',
      artworkUrl: params.get('playArt') || null,
    };
    window.history.replaceState({}, '', '/app');
    if (!state.user && !state.guestMode) {
      state.guestMode = true;
      updateAuthGate();
    }
    const card = document.getElementById('shared-track-card');
    card.hidden = false;
    card.innerHTML = `
      <div class="spotlight-card" id="shared-play-trigger">
        <img class="spotlight-art" src="${esc(artworkFor(track))}" alt="" />
        <div class="spotlight-body">
          <span class="spotlight-badge">Música compartilhada</span>
          <h3>${esc(track.title)}</h3>
          <p>${esc(track.artist)}</p>
          <button type="button" class="pill-btn primary sm">${ICONS.play}<span>Ouvir agora</span></button>
        </div>
      </div>`;
    document.getElementById('shared-play-trigger').addEventListener('click', () => {
      playTrack(track);
      card.hidden = true;
    });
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
    // Unlock iOS Safari audio session synchronously inside the user tap gesture
    setBackgroundSessionActive(true);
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
      if (data.currentTrack) {
        await syncFromJamRoom(data, true);
      }
    } catch (err) {
      toast(err.message || 'Sala não encontrada.');
    }
  }

  async function syncFromJamRoom(room, forcePlay = false) {
    if (!room || !room.currentTrack) return;
    const isSameTrack = state.currentTrack && state.currentTrack.id === room.currentTrack.id;
    const targetSec = Math.max(0, (room.livePositionMs || room.positionMs || 0) / 1000);

    if (!isSameTrack || forcePlay) {
      await playTrack(room.currentTrack);
      if (targetSec > 3) {
        setTimeout(() => {
          if (state.currentTrack && state.currentTrack.id === room.currentTrack.id) {
            seekTo(targetSec);
          }
        }, 1400);
      }
      return;
    }

    if (room.isPlaying && !state.isPlaying) {
      togglePlayPause();
    } else if (!room.isPlaying && state.isPlaying) {
      togglePlayPause();
    }
    if (Math.abs(targetSec - state.positionSec) > 6.5) {
      seekTo(targetSec);
    }
  }

  function enterJamState(room, isHost, user) {
    state.jam = { code: room.code, isHost, user, room, miss404: 0 };
    renderJamUi();
    clearInterval(state.jamPollTimer);
    state.jamPollTimer = setInterval(pollJamRoom, 3500);
  }

  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible' && state.jam) {
      pollJamRoom();
    }
  });

  async function pollJamRoom() {
    if (!state.jam) return;
    const { code, user } = state.jam;
    try {
      const resp = state.jam.isHost
        ? await fetch(`/api/jam/${encodeURIComponent(code)}/state`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              memberId: user.id,
              userName: user.displayName,
              photoUrl: user.photoUrl || null,
              currentTrack: state.currentTrack,
              isPlaying: state.isPlaying,
              positionMs: Math.round(state.positionSec * 1000),
            }),
          })
        : await fetch(`/api/jam/${encodeURIComponent(code)}/sync`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              memberId: user.id,
              userName: user.displayName,
              photoUrl: user.photoUrl || null,
            }),
          });
      if (resp.status === 404) {
        let closed = false;
        try {
          const err = await resp.json();
          closed = err?.closed === true;
        } catch {}
        state.jam.miss404 = (state.jam.miss404 || 0) + 1;
        if (closed || state.jam.miss404 >= 4) {
          clearInterval(state.jamPollTimer);
          state.jam = null;
          renderJamUi();
          toast('A sala Zynk Jam foi encerrada.');
        }
        return;
      }
      if (!resp.ok) return;
      state.jam.miss404 = 0;
      const room = await resp.json();
      state.jam.room = room;
      state.jam.isHost = room.hostId === user.id;
      renderJamUi();
      if (!state.jam.isHost && room.currentTrack) {
        await syncFromJamRoom(room, false);
      }
    } catch {}
  }

  async function transferJamHost(targetMemberId, targetName) {
    if (!state.jam || !state.jam.isHost) return;
    try {
      const resp = await fetch(`/api/jam/${encodeURIComponent(state.jam.code)}/transfer-host`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ memberId: state.jam.user.id, newHostId: targetMemberId }),
      });
      if (!resp.ok) return;
      const room = await resp.json();
      state.jam.room = room;
      state.jam.isHost = room.hostId === state.jam.user.id;
      renderJamUi();
      toast(`${targetName} agora é o Host da sala.`);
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
          userName: state.jam.user.displayName,
          photoUrl: state.jam.user.photoUrl || null,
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
    const rawProfiles = Array.isArray(room.memberProfiles) && room.memberProfiles.length > 0
      ? room.memberProfiles
      : (room.members || []).map((m) => (typeof m === 'string'
        ? { name: m, photoUrl: null, isHost: m === room.hostName }
        : m));
    const membersEl = document.getElementById('jam-members-list');
    membersEl.innerHTML = rawProfiles.map((m) => {
      const canPass = state.jam.isHost && !m.isHost && m.id;
      return `
      <span class="jam-member-pill" ${canPass ? `data-pass-host="${esc(m.id)}" data-pass-name="${esc(m.name || 'Ouvinte')}" style="cursor:pointer;border:1px solid var(--accent)" title="Passar controle de Host"` : ''}>
        ${m.photoUrl ? `<img src="${esc(m.photoUrl)}" alt="" />` : ''}
        <span>${esc(m.name || 'Ouvinte')}</span>
        ${m.isHost ? '<span class="host-tag">Host</span>' : (canPass ? '<span class="host-tag">Passar Host</span>' : '')}
      </span>`;
    }).join('');
    membersEl.querySelectorAll('[data-pass-host]').forEach((el) => {
      el.addEventListener('click', () => transferJamHost(el.dataset.passHost, el.dataset.passName));
    });
    const nowBox = document.getElementById('jam-now-playing');
    if (room.currentTrack) {
      nowBox.innerHTML = `
        <div class="row-gap" style="justify-content:space-between">
          <p class="muted sm" style="flex:1;min-width:0">Tocando na sala: <strong>${esc(room.currentTrack.title)}</strong> — ${esc(room.currentTrack.artist)}</p>
          ${!state.jam.isHost
            ? `<button type="button" class="pill-btn primary sm" id="jam-sync-play-btn">${ICONS.play}<span>Ouvir sincronizado</span></button>`
            : ''}
        </div>`;
      const syncBtn = document.getElementById('jam-sync-play-btn');
      if (syncBtn) {
        syncBtn.addEventListener('click', () => {
          setBackgroundSessionActive(true);
          syncFromJamRoom(state.jam.room, true);
        });
      }
    } else {
      nowBox.innerHTML = '<p class="muted sm">Nenhuma música tocando ainda. Busque uma faixa e dê play.</p>';
    }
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
      state.followersList = data.followers || [];
      state.followingList = data.following || [];
      state.followingIds = new Set(state.followingList.map((x) => x.userId || x.id));
    } catch {}
  }

  function openSocialListModal(title, list) {
    document.getElementById('social-list-title').textContent = title;
    const body = document.getElementById('social-list-body');
    if (!list || list.length === 0) {
      body.innerHTML = '<div class="empty-card">Ninguém por aqui ainda.</div>';
    } else {
      body.innerHTML = list.map((u) => `
        <div class="social-row">
          <div>
            <strong>${esc(u.displayName || 'Ouvinte')}</strong>
          </div>
        </div>`).join('');
    }
    document.getElementById('social-list-modal').hidden = false;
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
    state.activeTab = tab;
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
  document.getElementById('import-playlist-btn').addEventListener('click', importPlaylistPrompt);
  document.getElementById('reorder-playlists-btn').addEventListener('click', () => {
    if (state.playlists.length < 2) {
      toast('Crie pelo menos 2 playlists para alterar a ordem.');
      return;
    }
    state.reorderingPlaylists = !state.reorderingPlaylists;
    renderLibrary();
  });
  document.getElementById('playlist-back-btn').addEventListener('click', () => {
    state.openPlaylistId = null;
    state.openCollabCode = null;
    renderLibrary();
  });
  document.getElementById('collab-create-btn').addEventListener('click', async () => {
    if (!state.user) return toast('Entre com Google para criar playlists colaborativas.');
    const name = window.prompt('Nome da playlist colaborativa:');
    if (!name || !name.trim()) return;
    const resp = await fetch('/api/collab-playlists/create', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ownerId: state.user.id, ownerName: state.user.displayName, name: name.trim() }),
    });
    if (resp.ok) {
      const d = await resp.json();
      await loadCollabPlaylists();
      state.openCollabCode = d.playlist.code;
      renderLibrary();
      navigator.clipboard?.writeText(d.playlist.code).catch(() => {});
      toast(`Colaborativa criada! Código ${d.playlist.code} copiado.`);
    }
  });
  document.getElementById('collab-join-btn').addEventListener('click', async () => {
    if (!state.user) return toast('Entre com Google para entrar em colaborativas.');
    const raw = window.prompt('Digite o código de convite (ex: COLLAB-4821):');
    if (!raw || !raw.trim()) return;
    const code = raw.trim().toUpperCase().startsWith('COLLAB-') ? raw.trim().toUpperCase() : `COLLAB-${raw.trim().toUpperCase()}`;
    const resp = await fetch(`/api/collab-playlists/${encodeURIComponent(code)}/join`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: state.user.id, userName: state.user.displayName }),
    });
    const d = await resp.json();
    if (!resp.ok) return toast(d.error || 'Playlist colaborativa não encontrada.');
    await loadCollabPlaylists();
    state.openCollabCode = d.playlist.code;
    renderLibrary();
    toast(`Você entrou em "${d.playlist.name}".`);
  });
  document.getElementById('now-share-btn').addEventListener('click', shareCurrentTrack);
  const shareToggle = document.getElementById('share-activity-toggle');
  shareToggle.checked = state.shareActivity;
  shareToggle.addEventListener('change', () => {
    state.shareActivity = shareToggle.checked;
    localStorage.setItem(STORAGE_KEYS.shareActivity, state.shareActivity ? '1' : '0');
    reportNowPlayingActivity(state.currentTrack, state.isPlaying);
  });
  document.getElementById('refresh-friends-activity-btn').addEventListener('click', refreshFriendsActivity);
  document.querySelectorAll('[data-lib-tab]').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.libTab = btn.dataset.libTab;
      state.reorderingPlaylists = false;
      document.querySelectorAll('[data-lib-tab]').forEach((b) => b.classList.toggle('is-active', b === btn));
      renderLibrary();
    });
  });

  // Recap & Creator Studio
  const openRecap = () => {
    if (state.activeTab !== 'recap') state.previousTab = state.activeTab;
    switchTab('recap');
    renderRecapView();
  };
  document.getElementById('open-recap-btn').addEventListener('click', openRecap);
  document.getElementById('profile-recap-btn').addEventListener('click', openRecap);
  document.getElementById('recap-back-btn').addEventListener('click', () => switchTab(state.previousTab || 'home'));

  // In-app Notifications
  state.notifications = [];
  state.notificationsUnread = 0;

  function formatNotifRelative(iso) {
    const ms = Date.now() - (Date.parse(iso || '') || Date.now());
    if (ms < 60000) return 'agora';
    if (ms < 3600000) return `há ${Math.floor(ms / 60000)} min`;
    if (ms < 86400000) return `há ${Math.floor(ms / 3600000)} h`;
    return `há ${Math.floor(ms / 86400000)} d`;
  }

  function updateNotifBadge() {
    const btn = document.getElementById('open-notifications-btn');
    const badge = document.getElementById('notif-badge');
    const unread = Number(state.notificationsUnread || 0);
    if (btn) {
      btn.classList.toggle('has-unread', unread > 0);
      btn.classList.toggle('is-active', state.activeTab === 'notifications');
    }
    if (badge) {
      badge.hidden = unread <= 0;
      badge.textContent = unread > 99 ? '99+' : String(unread);
    }
  }

  function renderNotifications() {
    updateNotifBadge();
    const listEl = document.getElementById('notifications-list');
    const markAllBtn = document.getElementById('notif-mark-all-btn');
    const clearBtn = document.getElementById('notif-clear-btn');
    if (!listEl) return;
    if (!state.user || !state.user.id) {
      if (markAllBtn) markAllBtn.hidden = true;
      if (clearBtn) clearBtn.hidden = true;
      listEl.innerHTML = '<div class="empty-card">Entre com sua conta Google para receber notificações quando alguém seguir você, seguir de volta ou interagir com suas playlists.</div>';
      return;
    }
    const items = state.notifications || [];
    if (markAllBtn) markAllBtn.hidden = !(state.notificationsUnread > 0);
    if (clearBtn) clearBtn.hidden = items.length === 0;
    if (items.length === 0) {
      listEl.innerHTML = '<div class="empty-card">Tudo tranquilo por aqui. Novas notificações de seguidores, playlists colaborativas e Zynk Jam aparecerão aqui.</div>';
      return;
    }
    listEl.innerHTML = items.map((n) => {
      const initials = (n.actorName || 'Z').trim().slice(0, 2).toUpperCase();
      return `
        <div class="notif-item ${n.isRead ? '' : 'is-unread'}" data-notif-id="${esc(n.id)}" data-notif-route="${esc(n.targetRoute || '')}">
          <div class="notif-avatar">
            ${n.actorPhotoUrl ? `<img src="${esc(n.actorPhotoUrl)}" alt="" />` : esc(initials)}
          </div>
          <div class="notif-body">
            <div class="notif-title-row">
              ${n.isRead ? '' : '<span class="notif-dot"></span>'}
              <span>${esc(n.title)}</span>
              <span class="notif-time">${esc(formatNotifRelative(n.createdAt))}</span>
            </div>
            <div class="notif-text">${esc(n.body)}</div>
          </div>
        </div>`;
    }).join('');
    listEl.querySelectorAll('.notif-item').forEach((el) => {
      el.addEventListener('click', () => {
        const id = el.dataset.notifId;
        const route = el.dataset.notifRoute || '';
        markNotificationRead(id);
        if (route.startsWith('/library')) switchTab('library');
        else if (route.startsWith('/user/')) switchTab('profile');
        else if (route.startsWith('/home')) switchTab('home');
      });
    });
  }

  async function loadNotifications() {
    if (!state.user || !state.user.id) {
      state.notifications = [];
      state.notificationsUnread = 0;
      updateNotifBadge();
      return;
    }
    try {
      const resp = await fetch(`/api/notifications?userId=${encodeURIComponent(state.user.id)}`);
      if (!resp.ok) return;
      const data = await resp.json();
      state.notifications = Array.isArray(data.notifications) ? data.notifications : [];
      state.notificationsUnread = Number(data.unreadCount || 0);
      if (state.activeTab === 'notifications') renderNotifications();
      else updateNotifBadge();
    } catch {}
  }

  async function markNotificationRead(id) {
    if (!state.user || !state.user.id || !id) return;
    const item = state.notifications.find((n) => n.id === id);
    if (item && !item.isRead) {
      item.isRead = true;
      state.notificationsUnread = Math.max(0, state.notificationsUnread - 1);
      renderNotifications();
    }
    try {
      await fetch('/api/notifications/read', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ userId: state.user.id, id }),
      });
    } catch {}
  }

  async function markAllNotificationsRead() {
    if (!state.user || !state.user.id) return;
    state.notifications.forEach((n) => { n.isRead = true; });
    state.notificationsUnread = 0;
    renderNotifications();
    try {
      await fetch('/api/notifications/read', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ userId: state.user.id }),
      });
    } catch {}
  }

  async function clearNotifications() {
    if (!state.user || !state.user.id) return;
    state.notifications = [];
    state.notificationsUnread = 0;
    renderNotifications();
    try {
      await fetch(`/api/notifications?userId=${encodeURIComponent(state.user.id)}`, {
        method: 'DELETE',
      });
    } catch {}
  }

  document.getElementById('open-notifications-btn').addEventListener('click', () => {
    if (state.activeTab !== 'notifications') state.previousTab = state.activeTab;
    switchTab('notifications');
    renderNotifications();
    loadNotifications();
  });
  document.getElementById('notif-back-btn').addEventListener('click', () => {
    switchTab(state.previousTab || 'home');
    updateNotifBadge();
  });
  document.getElementById('notif-mark-all-btn').addEventListener('click', markAllNotificationsRead);
  document.getElementById('notif-clear-btn').addEventListener('click', clearNotifications);

  document.getElementById('profile-creator-btn').addEventListener('click', () => {
    switchTab('creator');
    loadMyCreatorTracks();
  });
  document.getElementById('creator-back-btn').addEventListener('click', () => switchTab('profile'));
  document.getElementById('creator-publish-form').addEventListener('submit', publishCreatorTrack);

  // Edit Profile Name & Followers/Following Modals
  document.getElementById('edit-profile-btn').addEventListener('click', () => {
    if (!state.user) return;
    const next = window.prompt('Novo nome de exibição:', state.user.displayName);
    if (!next || !next.trim()) return;
    state.user.displayName = next.trim();
    saveJson(STORAGE_KEYS.user, state.user);
    renderProfile();
    renderHome();
    scheduleCloudUpload();
    toast('Nome atualizado.');
  });
  document.getElementById('open-followers-btn').addEventListener('click', () => {
    openSocialListModal('Seguidores', state.followersList);
  });
  document.getElementById('open-following-btn').addEventListener('click', () => {
    openSocialListModal('Seguindo', state.followingList);
  });
  const socialModal = document.getElementById('social-list-modal');
  document.getElementById('close-social-list-modal').addEventListener('click', () => { socialModal.hidden = true; });
  socialModal.addEventListener('click', (e) => { if (e.target === socialModal) socialModal.hidden = true; });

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
  document.getElementById('now-artist').addEventListener('click', () => {
    if (state.currentTrack && state.currentTrack.artist) {
      openArtistProfile({ name: state.currentTrack.artist });
    }
  });
  document.getElementById('artist-back-btn').addEventListener('click', () => {
    switchTab(state.previousTab || 'home');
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
  document.getElementById('logout-btn').addEventListener('click', () => {
    clearTimeout(state.syncDebounce);
    state.user = null;
    state.guestMode = false;
    state.tracks = [];
    state.playlists = [];
    state.recent = [];
    state.playEvents = [];
    state.followersList = [];
    state.followingList = [];
    state.followingIds = new Set();
    state.openPlaylistId = null;
    state.reorderingPlaylists = false;
    state.reorderingPlaylistTracks = false;
    localStorage.removeItem(STORAGE_KEYS.user);
    localStorage.removeItem(STORAGE_KEYS.guestDismissed);
    localStorage.removeItem(STORAGE_KEYS.tracks);
    localStorage.removeItem(STORAGE_KEYS.playlists);
    localStorage.removeItem(STORAGE_KEYS.recent);
    localStorage.removeItem(STORAGE_KEYS.playEvents);
    closePlayer();
    renderProfile();
    renderHome();
    renderLibrary();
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

  function sendPwaMetricPing() {
    try {
      let cid = localStorage.getItem('zynk_cid_v1');
      if (!cid) {
        cid = 'pwa_' + Math.random().toString(36).slice(2) + Date.now().toString(36);
        localStorage.setItem('zynk_cid_v1', cid);
      }
      const isIosDevice = /iphone|ipad|ipod/i.test(navigator.userAgent || '');
      fetch('/api/metrics/ping', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          clientId: cid,
          platform: isIosDevice ? 'ios-web' : 'web-app',
          appVersion: '1.4.2',
          userId: state.user?.id || null,
          displayName: state.user?.displayName || null,
        }),
        keepalive: true,
      }).catch(() => {});
    } catch (_) {}
  }

  // --- BOOT ---
  updatePlayButtons();
  updateLikeButton();
  updateAuthGate();
  maybeShowIosBanner();
  renderProfile();
  renderHome();
  renderSearchHistory();
  hydrateMissingSearchHistoryImages();
  renderLibrary();
  loadTrendingAndArtists();
  loadCreatorTracks();
  handleSharedTrackFromUrl();
  handleAuthCallbackFromUrl().then(() => {
    if (state.user) {
      restoreCloudBackup(true);
      refreshSocialProfile();
      refreshFriendsActivity();
      loadCollabPlaylists();
      loadNotifications();
    }
    sendPwaMetricPing();
  });
  setInterval(() => {
    if (document.visibilityState === 'visible') {
      sendPwaMetricPing();
      if (state.user) loadNotifications();
    }
  }, 45000);
})();
