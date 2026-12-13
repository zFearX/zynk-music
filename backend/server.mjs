import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

// ZYNK-GUARD: Evita que o servidor caia por erros não tratados (Render Free).
process.on('uncaughtException', (err) => {
  console.error('Uncaught Exception:', err);
});
process.on('unhandledRejection', (reason, promise) => {
  console.error('Unhandled Rejection at:', promise, 'reason:', reason);
});

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ytdlpPath = path.join(__dirname, 'yt-dlp');
const CACHE_FILE = path.join(__dirname, 'cache.json');
const BACKUPS_FILE = path.join(__dirname, 'backups.json');

function loadEnv() {
  const envPath = path.join(__dirname, '.env');
  if (!fs.existsSync(envPath)) return;
  const lines = fs.readFileSync(envPath, 'utf8').split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq === -1) continue;
    const key = trimmed.slice(0, eq).trim();
    const val = trimmed.slice(eq + 1).trim();
    if (!process.env[key]) {
      process.env[key] = val;
    }
  }
}

loadEnv();

const PORT = Number(process.env.PORT || 8787);
const PUBLIC_BASE_URL = (process.env.PUBLIC_BASE_URL || '').trim().replace(/\/+$/, '');
const YOUTUBE_API_KEY = (process.env.YOUTUBE_API_KEY || '').trim();
const SPOTIFY_CLIENT_ID = (process.env.SPOTIFY_CLIENT_ID || '').trim();
const SPOTIFY_CLIENT_SECRET = (process.env.SPOTIFY_CLIENT_SECRET || '').trim();
const GOOGLE_CLIENT_ID = (process.env.GOOGLE_CLIENT_ID || '').trim();
const GOOGLE_CLIENT_SECRET = (process.env.GOOGLE_CLIENT_SECRET || '').trim();
const SUPABASE_URL = (process.env.SUPABASE_URL || '').trim().replace(/\/+$/, '');
const SUPABASE_ANON_KEY = (process.env.SUPABASE_ANON_KEY || '').trim();
const APP_LATEST_VERSION = (process.env.APP_LATEST_VERSION || '1.1.1').trim();
const APP_LATEST_BUILD = Number(process.env.APP_LATEST_BUILD || 5);
const APP_WINDOWS_URL = (process.env.APP_WINDOWS_URL || '').trim();
const APP_ANDROID_URL = (process.env.APP_ANDROID_URL || '').trim();
const APP_RELEASE_NOTES = (process.env.APP_RELEASE_NOTES || 'Zynk Music pronto para ouvir com amigos!').trim();
const GITHUB_REPO = (process.env.GITHUB_REPO || 'zFearX/zynk-music').trim();
const WEBSITE_DIR = path.join(__dirname, '..', 'website');
const ICON_FILE = path.join(__dirname, '..', 'assets', 'icon', 'zynk_icon.png');
let githubReleaseCache = null;
let githubReleasesListCache = null;

let spotifyToken = null;
let spotifyTokenExpiresAt = 0;
let spotifyBlockedUntil = 0;

const searchCache = new Map();
const suggestCache = new Map();
const resolveCache = new Map();
const artistCache = new Map();
const lyricsCache = new Map();
const jamRooms = new Map();
const googleAuthSessions = new Map();
const blockedVideoIds = new Set();
let ytSearchApiExhaustedUntil = 0;
let trendingCache = null;
const CACHE_TTL_MS = 1000 * 60 * 30; // 30 minutes
// ZYNK-GUARD: NÃO REMOVER. Flag Rota B (default OFF).
const ENABLE_STREAM_PROXY = process.env.ENABLE_STREAM_PROXY === 'true';
const streamTokens = new Map();   // token -> { videoId, exp }
const streamRateLimit = new Map(); // ip -> { count, reset }

function issueStreamToken(videoId) {
  const t = crypto.randomBytes(16).toString('hex');
  streamTokens.set(t, { videoId, exp: Date.now() + 60_000 });
  return t;
}
function consumeStreamToken(t) {
  const e = streamTokens.get(t);
  if (!e || Date.now() > e.exp) { streamTokens.delete(t); return null; }
  streamTokens.delete(t);
  return e.videoId;
}
function checkStreamRateLimit(ip) {
  const now = Date.now();
  const r = streamRateLimit.get(ip) ?? { count: 0, reset: now + 60_000 };
  if (now > r.reset) { r.count = 0; r.reset = now + 60_000; }
  r.count++; streamRateLimit.set(ip, r);
  return r.count <= 30;
}

// Load persistent resolve + blocked video cache from disk for instant startup
function loadDiskCache() {
  try {
    if (!fs.existsSync(CACHE_FILE)) return;
    const data = JSON.parse(fs.readFileSync(CACHE_FILE, 'utf8'));
    if (Array.isArray(data.blockedVideoIds)) {
      for (const id of data.blockedVideoIds) blockedVideoIds.add(id);
    }
    if (data.resolveCache && typeof data.resolveCache === 'object') {
      for (const [k, v] of Object.entries(data.resolveCache)) {
        if (v && Array.isArray(v.candidates)) {
          resolveCache.set(k, v);
        }
      }
    }
  } catch (_) {}
}

let saveTimer = null;
function scheduleSaveDiskCache() {
  if (saveTimer) return;
  saveTimer = setTimeout(() => {
    saveTimer = null;
    try {
      const obj = {
        blockedVideoIds: [...blockedVideoIds].slice(-500),
        resolveCache: Object.fromEntries([...resolveCache.entries()].slice(-500)),
      };
      fs.writeFileSync(CACHE_FILE, JSON.stringify(obj), 'utf8');
    } catch (_) {}
  }, 1500);
}

loadDiskCache();

function decodeHtmlEntities(str = '') {
  return str
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&#x27;/g, "'");
}

function normalizeText(str = '') {
  return str
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function parseIsoDurationMs(iso = '') {
  const match = /PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?/.exec(iso);
  if (!match) return 210000;
  const h = Number(match[1] || 0);
  const m = Number(match[2] || 0);
  const s = Number(match[3] || 0);
  const ms = (h * 3600 + m * 60 + s) * 1000;
  return ms > 0 ? ms : 210000;
}

function mapDeezerTrack(item) {
  return {
    id: `cat_${item.id}`,
    title: item.title || 'Sem título',
    artist: item.artist?.name || 'Artista',
    album: item.album?.title || 'Single',
    durationMs: (item.duration || 180) * 1000,
    source: 'catalog',
    sourceUri: item.preview || `catalog:track:${item.id}`,
    artworkUrl:
      item.album?.cover_medium ||
      item.album?.cover_big ||
      item.artist?.picture_medium ||
      null,
    accentColorValue: 0xFF9D6BFF,
  };
}

function mapDeezerArtist(item) {
  return {
    id: String(item.id),
    name: item.name || 'Artista',
    pictureUrl:
      item.picture_big || item.picture_medium || item.picture_xl || null,
    bannerUrl:
      item.picture_xl || item.picture_big || item.picture_medium || null,
    fans: item.nb_fan || 0,
    albums: item.nb_album || 0,
  };
}

function mapDeezerAlbum(item) {
  return {
    id: String(item.id),
    title: item.title || 'Álbum',
    coverUrl: item.cover_big || item.cover_medium || item.cover || null,
    releaseDate: item.release_date || '',
    recordType: item.record_type || 'album',
  };
}

async function getSpotifyAppToken() {
  if (spotifyToken && Date.now() < spotifyTokenExpiresAt) {
    return spotifyToken;
  }
  if (!SPOTIFY_CLIENT_ID || !SPOTIFY_CLIENT_SECRET) {
    return null;
  }

  const basic = Buffer.from(`${SPOTIFY_CLIENT_ID}:${SPOTIFY_CLIENT_SECRET}`).toString('base64');
  const resp = await fetch('https://accounts.spotify.com/api/token', {
    method: 'POST',
    headers: {
      Authorization: `Basic ${basic}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });

  if (!resp.ok) return null;

  const data = await resp.json();
  spotifyToken = data.access_token;
  spotifyTokenExpiresAt = Date.now() + ((data.expires_in || 3600) - 60) * 1000;
  return spotifyToken;
}

async function searchSpotify(query, limit = 10) {
  if (Date.now() < spotifyBlockedUntil) return [];
  const token = await getSpotifyAppToken();
  if (!token) return [];

  const url = new URL('https://api.spotify.com/v1/search');
  url.searchParams.set('q', query);
  url.searchParams.set('type', 'track');
  url.searchParams.set('limit', String(limit));
  url.searchParams.set('market', 'BR');

  const resp = await fetch(url, {
    headers: { Authorization: `Bearer ${token}` },
  });

  if (resp.status === 403) {
    spotifyBlockedUntil = Date.now() + 1000 * 60 * 15;
    return [];
  }
  if (!resp.ok) return [];

  const data = await resp.json();
  const items = data?.tracks?.items || [];

  return items.map((item) => {
    const artists = (item.artists || []).map((a) => a.name).filter(Boolean).join(', ');
    const images = item.album?.images || [];
    const artworkUrl = images[1]?.url || images[0]?.url || null;
    return {
      id: `sp_${item.id}`,
      title: item.name || 'Sem título',
      artist: artists || 'Artista Spotify',
      album: item.album?.name || 'Spotify',
      durationMs: item.duration_ms || 180000,
      source: 'spotify',
      sourceUri: item.preview_url || item.uri || `spotify:track:${item.id}`,
      artworkUrl,
      accentColorValue: 0xFF1DB954,
    };
  });
}

async function searchStudioCatalog(query, limit = 10) {
  const url = new URL('https://api.deezer.com/search');
  url.searchParams.set('q', query);
  url.searchParams.set('limit', String(limit));

  const resp = await fetch(url);
  if (!resp.ok) {
    throw new Error(`Catálogo de estúdio retornou HTTP ${resp.status}`);
  }

  const data = await resp.json();
  return (data?.data || []).map(mapDeezerTrack);
}

async function searchStudioArtists(query, limit = 5) {
  const url = new URL('https://api.deezer.com/search/artist');
  url.searchParams.set('q', query);
  url.searchParams.set('limit', String(limit));

  const resp = await fetch(url);
  if (!resp.ok) return [];
  const data = await resp.json();
  const artists = (data?.data || []).map(mapDeezerArtist);

  if (artists.length === 0) {
    const fallbackTracks = await searchStudioCatalog(query, 6).catch(() => []);
    const seen = new Set();
    const derived = [];
    for (const t of fallbackTracks) {
      if (seen.has(t.artist.toLowerCase())) continue;
      seen.add(t.artist.toLowerCase());
      const byExactName = await fetch(
        `https://api.deezer.com/search/artist?q=${encodeURIComponent(t.artist)}&limit=1`,
      );
      if (byExactName.ok) {
        const d = await byExactName.json();
        const first = d?.data?.[0];
        if (first) derived.push(mapDeezerArtist(first));
      }
      if (derived.length >= 3) break;
    }
    return derived;
  }

  return artists;
}

async function fetchArtistTopTracks(artistId, limit = 15) {
  const cached = artistCache.get(String(artistId));
  if (cached && Date.now() < cached.expiresAt) {
    return cached.payload;
  }

  const encId = encodeURIComponent(artistId);
  const [artistResp, topResp, albumsResp, relatedResp] = await Promise.all([
    fetch(`https://api.deezer.com/artist/${encId}`).catch(() => null),
    fetch(`https://api.deezer.com/artist/${encId}/top?limit=${limit}`).catch(() => null),
    fetch(`https://api.deezer.com/artist/${encId}/albums?limit=12`).catch(() => null),
    fetch(`https://api.deezer.com/artist/${encId}/related?limit=8`).catch(() => null),
  ]);

  let artist = null;
  if (artistResp && artistResp.ok) {
    const aData = await artistResp.json();
    if (aData && aData.id) artist = mapDeezerArtist(aData);
  }

  let topTracks = [];
  if (topResp && topResp.ok) {
    const tData = await topResp.json();
    topTracks = (tData?.data || []).map(mapDeezerTrack);
  }

  let albums = [];
  if (albumsResp && albumsResp.ok) {
    const alData = await albumsResp.json();
    albums = (alData?.data || []).map(mapDeezerAlbum);
  }

  let relatedArtists = [];
  if (relatedResp && relatedResp.ok) {
    const rData = await relatedResp.json();
    relatedArtists = (rData?.data || []).map(mapDeezerArtist);
  }

  const payload = { artist, topTracks, albums, relatedArtists };
  if (artist || topTracks.length > 0) {
    artistCache.set(String(artistId), {
      payload,
      expiresAt: Date.now() + CACHE_TTL_MS * 2,
    });
  }
  return payload;
}

let featuredArtistsCache = null;
async function fetchFeaturedArtists() {
  if (featuredArtistsCache && Date.now() < featuredArtistsCache.expiresAt) {
    return featuredArtistsCache.artists;
  }
  const seen = new Set();
  const list = [];

  // Pull real trending artists from Deezer Chart + curated Brazilian favorites
  try {
    const chartResp = await fetch('https://api.deezer.com/chart/0/artists?limit=12');
    if (chartResp.ok) {
      const data = await chartResp.json();
      for (const item of data?.data || []) {
        const a = mapDeezerArtist(item);
        if (!seen.has(a.id)) {
          seen.add(a.id);
          list.push(a);
        }
      }
    }
  } catch (_) {}

  const brSeeds = [
    'Matuê',
    'Henrique & Juliano',
    'Marília Mendonça',
    'Toque Dez',
    'Heitor Costa',
    'Grupo Menos É Mais',
    'Veigh',
    'The Weeknd',
  ];
  const seedResults = await Promise.all(
    brSeeds.map((name) => searchStudioArtists(name, 1).catch(() => [])),
  );
  const prioritized = [];
  for (const res of seedResults) {
    if (res[0] && !seen.has(res[0].id)) {
      seen.add(res[0].id);
      prioritized.push(res[0]);
    }
  }
  const finalArtists = [...prioritized, ...list].slice(0, 14);
  if (finalArtists.length > 0) {
    featuredArtistsCache = {
      artists: finalArtists,
      expiresAt: Date.now() + 1000 * 60 * 60,
    };
  }
  return finalArtists;
}

async function fetchRadioTracks(artistName, title, excludeIds = []) {
  const excluded = new Set(excludeIds.map((s) => s.trim()).filter(Boolean));
  const candidates = [];

  if (artistName) {
    const artists = await searchStudioArtists(artistName, 2);
    if (artists.length > 0) {
      const primaryId = artists[0].id;
      const [topData, relatedResp] = await Promise.all([
        fetchArtistTopTracks(primaryId, 10),
        fetch(`https://api.deezer.com/artist/${encodeURIComponent(primaryId)}/related?limit=4`),
      ]);
      candidates.push(...(topData.topTracks || []));

      if (relatedResp.ok) {
        const relData = await relatedResp.json();
        const relArtists = (relData?.data || []).slice(0, 3);
        const relTopLists = await Promise.all(
          relArtists.map((a) => fetchArtistTopTracks(a.id, 4).then((r) => r.topTracks || [])),
        );
        for (const list of relTopLists) {
          candidates.push(...list);
        }
      }
    }
  }

  if (candidates.length < 5 && (artistName || title)) {
    const extra = await searchStudioCatalog(`${artistName} ${title}`.trim(), 10);
    candidates.push(...extra);
  }

  if (candidates.length === 0) {
    candidates.push(...(await fetchTrendingStudioTracks()));
  }

  const seen = new Set();
  const filtered = [];
  for (const track of candidates) {
    if (excluded.has(track.id) || seen.has(track.id)) continue;
    if (title && track.title.toLowerCase() === title.toLowerCase()) continue;
    seen.add(track.id);
    filtered.push(track);
  }

  for (let i = filtered.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [filtered[i], filtered[j]] = [filtered[j], filtered[i]];
  }

  return filtered.slice(0, 10);
}

async function fetchTrendingStudioTracks() {
  if (trendingCache && Date.now() < trendingCache.expiresAt) {
    return trendingCache.tracks;
  }

  const resp = await fetch('https://api.deezer.com/chart/0/tracks?limit=12');
  if (!resp.ok) return [];
  const data = await resp.json();
  const tracks = (data?.data || []).map(mapDeezerTrack);

  if (tracks.length > 0) {
    trendingCache = { tracks, expiresAt: Date.now() + 1000 * 60 * 60 };
  }
  return tracks;
}

async function fetchYouTubeVideoDetails(videoIds) {
  if (!YOUTUBE_API_KEY || videoIds.length === 0) return new Map();
  const url = new URL('https://www.googleapis.com/youtube/v3/videos');
  url.searchParams.set('part', 'status,contentDetails,statistics');
  url.searchParams.set('id', videoIds.join(','));
  url.searchParams.set('key', YOUTUBE_API_KEY);

  const resp = await fetch(url);
  if (!resp.ok) return new Map();
  const data = await resp.json();
  const map = new Map();
  for (const item of data?.items || []) {
    const blocked = item?.contentDetails?.regionRestriction?.blocked || [];
    const allowed = item?.contentDetails?.regionRestriction?.allowed || null;
    const regionOk = !blocked.includes('BR') && (!allowed || allowed.includes('BR'));
    map.set(item.id, {
      embeddable: item?.status?.embeddable !== false && regionOk,
      durationMs: parseIsoDurationMs(item?.contentDetails?.duration || ''),
      viewCount: Number(item?.statistics?.viewCount || 0),
    });
  }
  return map;
}

function parseClockDurationMs(text = '') {
  const clean = String(text || '').trim();
  if (!clean) return 0;
  const parts = clean.split(':').map((p) => Number(p.replace(/[^0-9]/g, '')));
  if (parts.some((n) => Number.isNaN(n))) return 0;
  if (parts.length === 3) return ((parts[0] * 3600) + (parts[1] * 60) + parts[2]) * 1000;
  if (parts.length === 2) return ((parts[0] * 60) + parts[1]) * 1000;
  return 0;
}

function parseViewCountText(text = '') {
  const digits = String(text || '').replace(/[^0-9]/g, '');
  return digits ? Number(digits) : 0;
}

function collectVideoRenderers(node, out = []) {
  if (!node || typeof node !== 'object') return out;
  if (Array.isArray(node)) {
    for (const item of node) collectVideoRenderers(item, out);
    return out;
  }
  if (node.videoRenderer && node.videoRenderer.videoId) {
    out.push(node.videoRenderer);
    return out;
  }
  for (const val of Object.values(node)) {
    if (val && typeof val === 'object') collectVideoRenderers(val, out);
  }
  return out;
}

async function searchYouTubeWeb(query, limit = 16) {
  const url = `https://www.youtube.com/results?search_query=${encodeURIComponent(query)}&hl=pt&gl=BR`;
  const resp = await fetch(url, {
    headers: {
      'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      'Accept-Language': 'pt-BR,pt;q=0.9,en;q=0.8',
      Cookie: 'SOCS=CAI',
    },
    signal: AbortSignal.timeout(10000),
  });
  if (!resp.ok) return [];
  const html = await resp.text();
  const match = html.match(/var ytInitialData\s*=\s*(\{[\s\S]*?\});<\/script>/);
  if (!match) return [];

  let data;
  try {
    data = JSON.parse(match[1]);
  } catch (_) {
    return [];
  }

  const renderers = collectVideoRenderers(
    data?.contents?.twoColumnSearchResultsRenderer?.primaryContents || data,
  );
  const rawItems = [];
  const seen = new Set();
  for (const v of renderers) {
    const videoId = v?.videoId;
    if (!videoId || seen.has(videoId) || blockedVideoIds.has(videoId)) continue;
    // Skip live streams (no lengthText)
    const lengthText = v?.lengthText?.simpleText || '';
    if (!lengthText) continue;
    seen.add(videoId);
    const title = (v?.title?.runs || []).map((r) => r.text).join('') || v?.title?.simpleText || '';
    const channel = (v?.ownerText?.runs || []).map((r) => r.text).join('') ||
      (v?.longBylineText?.runs || []).map((r) => r.text).join('') ||
      'YouTube';
    const thumbs = v?.thumbnail?.thumbnails || [];
    const artworkUrl = thumbs[thumbs.length - 1]?.url || null;
    rawItems.push({
      videoId,
      title: decodeHtmlEntities(title || 'Vídeo YouTube'),
      channel: decodeHtmlEntities(channel),
      durationMs: parseClockDurationMs(lengthText),
      viewCount: parseViewCountText(v?.viewCountText?.simpleText || ''),
      artworkUrl,
    });
    if (rawItems.length >= Math.min(limit + 8, 25)) break;
  }

  if (rawItems.length === 0) return [];

  // Verify embeddability + region via videos.list (costs only 1 unit out of 10,000/day!)
  let detailsMap = new Map();
  try {
    detailsMap = await fetchYouTubeVideoDetails(rawItems.map((i) => i.videoId));
  } catch (_) {}

  const result = [];
  for (const item of rawItems) {
    const detail = detailsMap.get(item.videoId);
    if (detail && !detail.embeddable) continue;
    result.push({
      id: `yt_${item.videoId}`,
      title: item.title,
      artist: item.channel,
      album: 'YouTube Music',
      durationMs: detail?.durationMs || item.durationMs || 210000,
      viewCount: detail?.viewCount || item.viewCount || 0,
      source: 'youtube',
      sourceUri: `youtube:video:${item.videoId}`,
      artworkUrl: item.artworkUrl,
      accentColorValue: 0xFFFF3B5C,
    });
    if (result.length >= limit) break;
  }
  return result;
}

async function searchYouTubeApi(query, limit = 10) {
  if (!YOUTUBE_API_KEY || Date.now() < ytSearchApiExhaustedUntil) {
    return [];
  }

  const url = new URL('https://www.googleapis.com/youtube/v3/search');
  url.searchParams.set('part', 'snippet');
  url.searchParams.set('type', 'video');
  url.searchParams.set('videoEmbeddable', 'true');
  url.searchParams.set('maxResults', String(Math.min(limit + 6, 25)));
  url.searchParams.set('q', query);
  url.searchParams.set('key', YOUTUBE_API_KEY);

  const resp = await fetch(url, { signal: AbortSignal.timeout(10000) });
  if (!resp.ok) {
    if (resp.status === 403 || resp.status === 429) {
      ytSearchApiExhaustedUntil = Date.now() + 60 * 60 * 1000;
    }
    return [];
  }

  const data = await resp.json();
  const rawItems = (data?.items || []).filter(
    (item) => item?.id?.videoId && !blockedVideoIds.has(item.id.videoId),
  );
  const ids = rawItems.map((i) => i.id.videoId);
  const detailsMap = await fetchYouTubeVideoDetails(ids);

  const result = [];
  for (const item of rawItems) {
    const videoId = item.id.videoId;
    const detail = detailsMap.get(videoId);
    if (detail && !detail.embeddable) continue;

    const snippet = item.snippet || {};
    const thumbs = snippet.thumbnails || {};
    const artworkUrl =
      thumbs.medium?.url || thumbs.high?.url || thumbs.default?.url || null;

    result.push({
      id: `yt_${videoId}`,
      title: decodeHtmlEntities(snippet.title || 'Vídeo YouTube'),
      artist: decodeHtmlEntities(snippet.channelTitle || 'YouTube'),
      album: 'YouTube Music',
      durationMs: detail?.durationMs || 210000,
      viewCount: detail?.viewCount || 0,
      source: 'youtube',
      sourceUri: `youtube:video:${videoId}`,
      artworkUrl,
      accentColorValue: 0xFFFF3B5C,
    });
    if (result.length >= limit) break;
  }
  return result;
}

async function searchYouTube(query, limit = 10) {
  // Primary: zero-quota public YouTube search + 1-unit videos.list embeddability check.
  // Prevents ever hitting the 100/day search.list quota cap (429 RESOURCE_EXHAUSTED).
  try {
    const webResults = await searchYouTubeWeb(query, limit);
    if (webResults.length > 0) return webResults;
  } catch (_) {}

  // Backup: official YouTube Data API v3 search.list
  return searchYouTubeApi(query, limit);
}

const STOP_WORDS = new Set([
  'de', 'do', 'da', 'dos', 'das', 'em', 'no', 'na', 'nos', 'nas',
  'com', 'sem', 'por', 'pra', 'para', 'que', 'uma', 'uns', 'umas',
  'the', 'and', 'for', 'you', 'with', 'from', 'this', 'that',
]);

function extractSequelNumbers(raw = '', artistToIgnore = '') {
  let s = String(raw || '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '');

  // Strip artist name first so numbered artist names (e.g. "7 Minutoz", "5 a Seco")
  // never trigger false sequel numbers.
  if (artistToIgnore) {
    const normArt = normalizeText(artistToIgnore);
    if (normArt.length >= 2) {
      s = s.replace(normArt, ' ');
    }
  }

  const nums = new Set();
  // Match explicit sequel patterns: "2.0", "3.0", "pt 2", "parte 3", "vol 2", "vol. 4", "#2"
  const explicitRe =
    /(?:^|[\s\-(])(?:(?:pt|parte|vol|volume|cap|ep|edicao)\.?\s*([2-9]|1[0-9])|#([2-9]|1[0-9])|([2-9]|1[0-9])\.0)\b/g;
  let m;
  while ((m = explicitRe.exec(s)) !== null) {
    const n = m[1] || m[2] || m[3];
    if (n) nums.add(n);
  }

  // Match trailing sequel numbers AFTER words (e.g. "resenha do arrocha 3", "poesia acustica 14")
  // Note: requires a preceding letter word so titles STARTING with a number ("3 Dias Virado")
  // are NOT falsely flagged as sequels!
  const cleanNoParen = s.replace(/\([^)]*\)|\[[^\]]*\]/g, ' ');
  const trailingRe = /[a-z]{2,}\s+([2-9]|1[0-9])(?:\s|$|[-–—|'"\)\]])/g;
  while ((m = trailingRe.exec(cleanNoParen)) !== null) {
    nums.add(m[1]);
  }
  if (/\bii\b/.test(cleanNoParen)) nums.add('2');
  if (/\biii\b/.test(cleanNoParen)) nums.add('3');
  if (/\biv\b/.test(cleanNoParen)) nums.add('4');
  return nums;
}

function stripTitleEditionNoise(title = '') {
  return String(title || '')
    .replace(/\s*[\(\[][^\)\]]*[\)\]]\s*/g, ' ')
    .replace(
      /\s*[-–—]\s*(ao vivo|ac[uú]stico|live|official.*|clipe.*|v[ií]deo.*|audio.*|[aá]udio.*|remix|remaster.*|radio edit|single.*|vers[aã]o.*|part\.?.*|feat\.?.*|ft\.?.*)$/i,
      '',
    )
    .replace(/\s+/g, ' ')
    .trim();
}

async function resolveYouTubeCandidates(title, artist, album = '', durationMs = 0) {
  const normTitle = normalizeText(title);
  const normArtist = normalizeText(artist);
  const normAlbum = normalizeText(album);
  const cleanTitleForQuery = stripTitleEditionNoise(title) || title;
  const normCleanTitle = normalizeText(cleanTitleForQuery);
  const key = `${normArtist}::${normCleanTitle || normTitle}`;

  const cached = resolveCache.get(key);
  if (cached && Date.now() < cached.expiresAt) {
    const cleanCached = cached.candidates.filter((id) => !blockedVideoIds.has(id));
    if (cleanCached.length >= 2) return cleanCached;
  }

  // Run primary search + backup lyric/audio search in parallel (zero search.list quota!).
  // Official clips still rank #1, while verified full-length lyric uploads act as instant
  // backups if a record label blocks official embeds with runtime Error 150.
  const query = `${artist} ${cleanTitleForQuery}`.trim();
  const extraQuery = `${artist} ${cleanTitleForQuery} letra`.trim();
  const [primaryResults, extraResults] = await Promise.all([
    searchYouTube(query, 16).catch(() => []),
    searchYouTube(extraQuery, 10).catch(() => []),
  ]);

  const seenUris = new Set();
  let results = [];
  for (const item of [...primaryResults, ...extraResults]) {
    if (!item?.sourceUri || seenUris.has(item.sourceUri)) continue;
    seenUris.add(item.sourceUri);
    results.push(item);
  }
  const titleWords = normCleanTitle.split(' ').filter((w) => w.length >= 2);
  const distinctiveTitleWords = titleWords.filter(
    (w) => w.length >= 3 && !STOP_WORDS.has(w),
  );
  const primaryArtistNorm = normalizeText(
    artist.split(/[,;&]|\bfeat\.?\b|\bft\.?\b|\bpart\.?\b/i)[0] || artist,
  );
  const artistTokens = primaryArtistNorm.split(' ').filter((w) => w.length >= 2);

  const filterTitleMatched = (list) =>
    list.filter((t) => {
      const vTitle = normalizeText(t.title);
      if (!vTitle) return false;
      if (normCleanTitle && vTitle.includes(normCleanTitle)) return true;
      if (normTitle && vTitle.includes(normTitle)) return true;
      if (titleWords.length === 0) return false;
      const allMatched = titleWords.filter((w) => vTitle.includes(w)).length;
      if (distinctiveTitleWords.length > 0) {
        const distMatched = distinctiveTitleWords.filter((w) =>
          vTitle.includes(w),
        ).length;
        if (distMatched / distinctiveTitleWords.length < 0.8) return false;
      }
      return allMatched / titleWords.length >= 0.72;
    });

  let titleMatchedResults = filterTitleMatched(results);

  // If still fewer than 2 matches (e.g. accented/English track), try an "audio" query
  if (titleMatchedResults.length < 2) {
    try {
      const audioExtra = await searchYouTube(
        `${artist} ${cleanTitleForQuery} audio`.trim(),
        10,
      );
      for (const item of audioExtra) {
        if (item?.sourceUri && !seenUris.has(item.sourceUri)) {
          seenUris.add(item.sourceUri);
          results.push(item);
        }
      }
      titleMatchedResults = filterTitleMatched(results);
    } catch (_) {}
  }

  const wantsFeat =
    normTitle.includes('feat') ||
    normTitle.includes(' ft ') ||
    normTitle.includes('part') ||
    normArtist.includes(',') ||
    normArtist.includes('feat');

  const unwantedModifiers = [
    'cover',
    'remix',
    'slowed',
    'reverb',
    'sped up',
    'spedup',
    'speed up',
    'speedup',
    'acelerado',
    'acelerada',
    'grave',
    'com grave',
    'grave forte',
    'estourado',
    'estourada',
    'bass boosted',
    'bass boost',
    'mega funk',
    'megafunk',
    'mashup',
    'nightcore',
    'chipmunk',
    'karaoke',
    'instrumental',
    'playback',
    'acapella',
    'a capella',
    'sem voz',
    'so voz',
    'parodia',
    'tributo',
    'reaction',
    'reagindo',
    'tutorial',
    'cifra',
    'violao',
    'piano version',
    '8d',
    '8d audio',
    'lofi',
    'lo fi',
    'versao',
    'shorts',
    'teaser',
    'trecho',
    'preview',
    'status whatsapp',
    'status para whatsapp',
    'tiktok',
    'tik tok',
    'drum cam',
    'guitar cover',
    'bass cover',
    'rock in rio',
    'lollapalooza',
    'nao usado',
    'sem corte',
    'album completo',
    'full album',
    'pot pourri',
    'medley',
    'compilado',
    'coletanea',
    'show completo',
    'dvd completo',
    'as melhores',
    '1 hora',
    '1 hour',
    '10 horas',
    '10 hours',
    'extended',
    'loop',
  ];

  // HARD GATE 2: Filter out YouTube Shorts (<75s for normal songs) & full albums/DVDs (>2.2x duration)
  const filteredResults = titleMatchedResults.filter((t) => {
    const vTitle = normalizeText(t.title);
    if (vTitle.includes('shorts') || t.title.toLowerCase().includes('#short')) {
      return false;
    }
    if (durationMs >= 95000 && t.durationMs > 0) {
      if (t.durationMs < 75000) return false;
      if (t.durationMs > Math.max(durationMs * 2.2, 600000)) return false;
    }
    return true;
  });

  const reqSequels = extractSequelNumbers(title, artist);

  // HARD GATE 3: Never play a sequel (e.g. "Resenha do Arrocha 3.0") when the
  // user requested the original (no sequel number), and vice-versa!
  const sequelSafeResults = filteredResults.filter((t) => {
    const vSequels = extractSequelNumbers(t.title, artist);
    if (reqSequels.size === 0) {
      return vSequels.size === 0;
    }
    for (const n of reqSequels) {
      if (vSequels.has(n)) return true;
    }
    return false;
  });

  const postSequelPool =
    sequelSafeResults.length > 0
      ? sequelSafeResults
      : (filteredResults.length > 0 ? filteredResults : titleMatchedResults);

  // HARD GATE 4: Prefer videos that explicitly match the requested artist (title
  // or channel) so a 100M-view song by a DIFFERENT artist with the same title
  // can NEVER hijack playback!
  const artistMatchedPool = postSequelPool.filter((t) => {
    if (!primaryArtistNorm) return true;
    const vTitle = normalizeText(t.title);
    const vChannel = normalizeText(t.artist);
    if (vTitle.includes(primaryArtistNorm) || vChannel.includes(primaryArtistNorm)) {
      return true;
    }
    if (artistTokens.length > 0) {
      const matched = artistTokens.filter(
        (tok) => vTitle.includes(tok) || vChannel.includes(tok),
      ).length;
      return matched / artistTokens.length >= 0.65;
    }
    return false;
  });

  const pool =
    artistMatchedPool.length > 0 ? artistMatchedPool : postSequelPool;

  const scored = pool.map((t, index) => {
    const vTitle = normalizeText(t.title);
    const vChannel = normalizeText(t.artist);
    let score = 10 - index;

    // Real popularity signal prevents low-view fake/troll reuploads (e.g. wrong
    // song uploaded with a popular title) from beating official millions-view uploads!
    const views = Number(t.viewCount || 0);
    if (views >= 10000000) score += 28;
    else if (views >= 1000000) score += 22;
    else if (views >= 100000) score += 14;
    else if (views >= 10000) score += 6;
    else if (views > 0 && views < 2500) score -= 14;

    // Extra sequel mismatch penalty in case pool fell back
    const vSequels = extractSequelNumbers(t.title, artist);
    if (reqSequels.size === 0 && vSequels.size > 0) {
      score -= 65;
    } else if (reqSequels.size > 0) {
      const hasReq = [...reqSequels].some((n) => vSequels.has(n));
      score += hasReq ? 22 : -55;
    }

    const channelHasArtist =
      primaryArtistNorm.length > 0 &&
      (vChannel.includes(primaryArtistNorm) ||
        (artistTokens.length > 0 &&
          artistTokens.every((tok) => vChannel.includes(tok))));

    if (channelHasArtist) {
      score += 24;
      if (vChannel.includes('topic') || vChannel.includes('vevo')) score += 10;
    }

    if (primaryArtistNorm && vTitle.startsWith(primaryArtistNorm)) {
      score += 14;
    } else if (primaryArtistNorm && vTitle.includes(primaryArtistNorm)) {
      score += 10;
    } else if (!channelHasArtist && primaryArtistNorm) {
      const anyArtistToken =
        artistTokens.length > 0 &&
        artistTokens.some((tok) => vTitle.includes(tok) || vChannel.includes(tok));
      score -= anyArtistToken ? 12 : 60;
    }

    if (normTitle && vTitle.includes(normTitle)) {
      score += 16;
    } else {
      const titleTokens = normTitle.split(' ').filter((w) => w.length >= 3);
      const matched = titleTokens.filter((tok) => vTitle.includes(tok)).length;
      if (titleTokens.length > 0 && matched === titleTokens.length) {
        score += 10;
      } else {
        score -= 16;
      }
    }

    if (
      normAlbum &&
      normAlbum !== 'single' &&
      normAlbum !== 'em alta' &&
      normAlbum !== normTitle &&
      vTitle.includes(normAlbum)
    ) {
      score += 12;
    }

    if (
      vTitle.includes('oficial') ||
      vTitle.includes('official') ||
      vTitle.includes('video oficial') ||
      vTitle.includes('clipe oficial') ||
      vTitle.includes('official audio')
    ) {
      score += 6;
    }

    // Strict duration alignment ensures full original track beats Shorts/teasers/DVDs
    if (durationMs > 30000 && t.durationMs > 0) {
      const diffSec = Math.abs(t.durationMs - durationMs) / 1000;
      const isOfficialClipIntro =
        channelHasArtist && t.durationMs > durationMs && diffSec <= 75;
      if (diffSec <= 10) {
        score += 24;
      } else if (diffSec <= 22) {
        score += 14;
      } else if (diffSec <= 38 || isOfficialClipIntro) {
        score += 4;
      } else if (diffSec > 95) {
        score -= 48;
      } else if (diffSec > 45) {
        score -= 26;
      }
    }

    const videoHasFeat =
      vTitle.includes('feat') ||
      vTitle.includes(' ft ') ||
      vTitle.includes('part ');
    if (!wantsFeat && videoHasFeat && !channelHasArtist) {
      score -= 18;
    } else if (!wantsFeat && videoHasFeat && !vTitle.startsWith(normArtist)) {
      score -= 14;
    }

    const paddedVTitle = ` ${vTitle} `;
    const paddedNormTitle = ` ${normTitle} `;
    for (const mod of unwantedModifiers) {
      if (
        paddedVTitle.includes(` ${mod} `) &&
        !paddedNormTitle.includes(` ${mod} `)
      ) {
        score -= 48;
      }
    }

    return {
      videoId: t.sourceUri.replace('youtube:video:', ''),
      score,
    };
  });

  scored.sort((a, b) => b.score - a.score);
  const candidates = [
    ...new Set(
      scored
        .map((s) => s.videoId)
        .filter((id) => Boolean(id) && !blockedVideoIds.has(id)),
    ),
  ].slice(0, 12);

  if (candidates.length > 0) {
    resolveCache.set(key, {
      candidates,
      expiresAt: Date.now() + CACHE_TTL_MS * 336,
    });
    scheduleSaveDiskCache();
  }
  return candidates;
}

function renderYouTubeEmbedHtml(videoId, candidates = [], initialGen = 1) {
  const cleanList = [videoId, ...candidates]
    .map((id) => id.replace(/[^a-zA-Z0-9_-]/g, ''))
    .filter((id) => Boolean(id) && !blockedVideoIds.has(id));
  const uniqueList = [...new Set(cleanList)];
  const initialId = uniqueList[0] || '';
  const safeGen = Number(initialGen) || 1;

  return `<!doctype html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <meta name="referrer" content="strict-origin-when-cross-origin" />
  <title>Zynk Player</title>
  <style>
    html, body, #player {
      margin: 0; padding: 0; width: 100%; height: 100%;
      background: #0B0D12; overflow: hidden;
    }
    iframe { width: 100%; height: 100%; border: 0; }
  </style>
</head>
<body>
  <div id="player"></div>
  <script src="https://www.youtube.com/iframe_api"></script>
  <script>
    let ytPlayer = null;
    let playerReady = false;
    let candidateIds = ${JSON.stringify(uniqueList)};
    let candidateIdx = 0;
    let pendingLoadAfterReady = false;
    let currentGen = ${safeGen};
    let desiredVolume = 85;
    let lastErrorCode = 0;
    let isSwitching = false;
    let allExhausted = false;

    function reportBlocked(badId, code) {
      if (!badId) return;
      try {
        fetch('/api/report-blocked?videoId=' + encodeURIComponent(badId) + '&code=' + encodeURIComponent(code || 0)).catch(() => {});
      } catch (_) {}
    }

    function startCurrentCandidate() {
      const id = candidateIds[candidateIdx];
      if (!id) {
        allExhausted = true;
        return;
      }
      if (!ytPlayer || !ytPlayer.loadVideoById) {
        pendingLoadAfterReady = true;
        return;
      }
      isSwitching = true;
      lastErrorCode = 0;
      allExhausted = false;
      try {
        ytPlayer.loadVideoById({ videoId: id, startSeconds: 0 });
        if (desiredVolume === 0) {
          ytPlayer.mute();
        } else {
          ytPlayer.unMute();
          ytPlayer.setVolume(desiredVolume);
        }
        ytPlayer.playVideo();
      } catch (_) {
        pendingLoadAfterReady = true;
      }
      setTimeout(() => { isSwitching = false; }, 1000);
    }

    function onYouTubeIframeAPIReady() {
      ytPlayer = new YT.Player('player', {
        host: 'https://www.youtube.com',
        width: '100%',
        height: '100%',
        videoId: '${initialId}',
        playerVars: {
          autoplay: 1,
          controls: 1,
          rel: 0,
          modestbranding: 1,
          playsinline: 1,
          enablejsapi: 1,
          origin: window.location.origin,
          widget_referrer: window.location.href
        },
        events: {
          onReady: function(ev) {
            playerReady = true;
            try {
              const iframe = ev.target.getIframe();
              if (iframe) {
                iframe.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
                iframe.setAttribute('allow', 'autoplay; encrypted-media; picture-in-picture');
              }
            } catch (_) {}
            if (pendingLoadAfterReady) {
              pendingLoadAfterReady = false;
              startCurrentCandidate();
            } else {
              ev.target.unMute();
              ev.target.setVolume(desiredVolume);
              ev.target.playVideo();
            }
          },
          onStateChange: function(ev) {
            if (ev.data === 1 || ev.data === 3) {
              isSwitching = false;
              lastErrorCode = 0;
            }
          },
          onError: function(ev) {
            lastErrorCode = ev.data || 0;
            const failedId = candidateIds[candidateIdx];
            if (lastErrorCode === 101 || lastErrorCode === 150) {
              reportBlocked(failedId, lastErrorCode);
            }
            if (candidateIdx + 1 < candidateIds.length) {
              candidateIdx++;
              startCurrentCandidate();
            } else {
              isSwitching = false;
              allExhausted = true;
            }
          }
        }
      });
    }

    window.zynkLoadCandidates = function(ids, gen) {
      if (!Array.isArray(ids) || ids.length === 0) return false;
      candidateIds = ids;
      candidateIdx = 0;
      currentGen = Number(gen) || (currentGen + 1);
      lastErrorCode = 0;
      allExhausted = false;
      if (ytPlayer && playerReady && ytPlayer.loadVideoById) {
        startCurrentCandidate();
        return true;
      }
      return false;
    };
    window.zynkPlay = function() {
      if (ytPlayer && playerReady && ytPlayer.playVideo) {
        if (desiredVolume > 0) {
          ytPlayer.unMute();
          ytPlayer.setVolume(desiredVolume);
        }
        ytPlayer.playVideo();
      }
    };
    window.zynkPause = function() {
      if (ytPlayer && playerReady && ytPlayer.pauseVideo) ytPlayer.pauseVideo();
    };
    window.zynkSeek = function(sec) {
      if (ytPlayer && playerReady && ytPlayer.seekTo) ytPlayer.seekTo(sec, true);
    };
    window.zynkSetVolume = function(vol) {
      desiredVolume = Math.max(0, Math.min(100, Number(vol) || 0));
      if (ytPlayer && playerReady && ytPlayer.setVolume) {
        if (desiredVolume === 0) {
          ytPlayer.mute();
        } else {
          ytPlayer.unMute();
          ytPlayer.setVolume(desiredVolume);
        }
      }
    };
    window.zynkGetState = function() {
      if (!ytPlayer || !playerReady || !ytPlayer.getCurrentTime) {
        return {
          positionMs: 0,
          durationMs: 0,
          state: -1,
          errorCode: lastErrorCode,
          videoId: candidateIds[candidateIdx] || '',
          gen: currentGen,
          switching: !allExhausted,
          exhausted: allExhausted
        };
      }
      return {
        positionMs: Math.round((ytPlayer.getCurrentTime() || 0) * 1000),
        durationMs: Math.round((ytPlayer.getDuration() || 0) * 1000),
        state: ytPlayer.getPlayerState ? ytPlayer.getPlayerState() : -1,
        errorCode: lastErrorCode,
        videoId: candidateIds[candidateIdx] || '',
        gen: currentGen,
        switching: isSwitching,
        exhausted: allExhausted
      };
    };
  </script>
</body>
</html>`;
}

async function readJsonBody(req) {
  const chunks = [];
  for await (const chunk of req) {
    chunks.push(chunk);
  }
  const raw = Buffer.concat(chunks).toString('utf8').trim();
  if (!raw) return {};
  return JSON.parse(raw);
}

function extractYouTubePlaylistId(input = '') {
  const trimmed = input.trim();
  if (/^(PL|OLAK5uy_|RDCLAK5uy_|UU|FL)[a-zA-Z0-9_-]{8,}$/.test(trimmed)) {
    return trimmed;
  }
  try {
    const u = new URL(trimmed);
    const list = u.searchParams.get('list');
    if (list && list.trim().length >= 8) return list.trim();
  } catch (_) {}
  return null;
}

function extractSpotifyPlaylistId(input = '') {
  const trimmed = input.trim();
  const uriMatch = /spotify:playlist:([a-zA-Z0-9]{10,})/.exec(trimmed);
  if (uriMatch) return uriMatch[1];
  try {
    const u = new URL(trimmed);
    if (u.hostname.includes('spotify.com')) {
      const m = /\/playlist\/([a-zA-Z0-9]{10,})/.exec(u.pathname);
      if (m) return m[1];
    }
  } catch (_) {}
  return null;
}

async function importYouTubePlaylist(playlistId) {
  if (!YOUTUBE_API_KEY) {
    throw new Error('YOUTUBE_API_KEY não configurada no servidor.');
  }

  // 1. Fetch playlist title & description
  const metaUrl = new URL('https://www.googleapis.com/youtube/v3/playlists');
  metaUrl.searchParams.set('part', 'snippet');
  metaUrl.searchParams.set('id', playlistId);
  metaUrl.searchParams.set('key', YOUTUBE_API_KEY);

  const metaResp = await fetch(metaUrl);
  if (!metaResp.ok) {
    const body = await metaResp.text();
    throw new Error(`YouTube playlists API retornou HTTP ${metaResp.status}: ${body}`);
  }
  const metaData = await metaResp.json();
  const plSnippet = metaData?.items?.[0]?.snippet;
  if (!plSnippet) {
    throw new Error('Playlist do YouTube não encontrada ou privada. Verifique se ela está como Pública ou Não listada.');
  }

  // 2. Fetch up to 100 items (2 pages of 50)
  const rawItems = [];
  let pageToken = '';
  for (let page = 0; page < 2; page++) {
    const itemsUrl = new URL('https://www.googleapis.com/youtube/v3/playlistItems');
    itemsUrl.searchParams.set('part', 'snippet,contentDetails');
    itemsUrl.searchParams.set('playlistId', playlistId);
    itemsUrl.searchParams.set('maxResults', '50');
    itemsUrl.searchParams.set('key', YOUTUBE_API_KEY);
    if (pageToken) itemsUrl.searchParams.set('pageToken', pageToken);

    const itemsResp = await fetch(itemsUrl);
    if (!itemsResp.ok) break;
    const itemsData = await itemsResp.json();
    rawItems.push(...(itemsData?.items || []));
    pageToken = itemsData?.nextPageToken || '';
    if (!pageToken) break;
  }

  const validItems = rawItems.filter((item) => {
    const vid = item?.contentDetails?.videoId || item?.snippet?.resourceId?.videoId;
    const title = item?.snippet?.title || '';
    return (
      Boolean(vid) &&
      title !== 'Deleted video' &&
      title !== 'Private video'
    );
  });

  // Fetch exact durations in batches of 50 (only 1 quota unit per 50 videos)
  const detailsMap = new Map();
  for (let i = 0; i < validItems.length; i += 50) {
    const batchIds = validItems
      .slice(i, i + 50)
      .map((it) => it?.contentDetails?.videoId || it?.snippet?.resourceId?.videoId)
      .filter(Boolean);
    const partial = await fetchYouTubeVideoDetails(batchIds);
    for (const [k, v] of partial.entries()) detailsMap.set(k, v);
  }

  const tracks = validItems.map((item) => {
    const videoId = item?.contentDetails?.videoId || item?.snippet?.resourceId?.videoId;
    const snippet = item.snippet || {};
    const thumbs = snippet.thumbnails || {};
    const artworkUrl =
      thumbs.medium?.url || thumbs.high?.url || thumbs.default?.url || null;
    const detail = detailsMap.get(videoId);
    const rawChannel =
      snippet.videoOwnerChannelTitle || snippet.channelTitle || 'YouTube';
    const cleanArtist = decodeHtmlEntities(rawChannel).replace(/\s*-\s*Topic$/i, '');

    return {
      id: `yt_${videoId}`,
      title: decodeHtmlEntities(snippet.title || 'Vídeo YouTube'),
      artist: cleanArtist,
      album: decodeHtmlEntities(plSnippet.title || 'YouTube Playlist'),
      durationMs: detail?.durationMs || 210000,
      viewCount: detail?.viewCount || 0,
      source: 'youtube',
      sourceUri: `youtube:video:${videoId}`,
      artworkUrl,
      accentColorValue: 0xFFFF3B5C,
    };
  });

  return {
    name: decodeHtmlEntities(plSnippet.title || 'Playlist YouTube'),
    description: decodeHtmlEntities(plSnippet.description || 'Importada do YouTube'),
    source: 'youtube',
    tracks,
  };
}

async function importSpotifyPlaylist(playlistId, userAccessToken = '') {
  const token = userAccessToken.trim() || (await getSpotifyAppToken());
  if (!token) {
    throw new Error('Credenciais do Spotify não configuradas no servidor.');
  }

  const resp = await fetch(
    `https://api.spotify.com/v1/playlists/${encodeURIComponent(playlistId)}?market=BR`,
    { headers: { Authorization: `Bearer ${token}` } },
  );

  if (resp.status === 403) {
    throw new Error(
      'O Spotify bloqueou a leitura direta via API (HTTP 403 — exige Spotify Premium ativo no dono do app). Dica: use a aba "Colar Lista de Músicas" ao lado para importar em segundos!',
    );
  }
  if (!resp.ok) {
    const body = await resp.text();
    throw new Error(`Spotify playlist API retornou HTTP ${resp.status}: ${body}`);
  }

  const data = await resp.json();
  const items = data?.tracks?.items || [];
  const tracks = [];
  for (const raw of items) {
    const item = raw?.track;
    if (!item || !item.id) continue;
    const artists = (item.artists || []).map((a) => a.name).filter(Boolean).join(', ');
    const images = item.album?.images || [];
    tracks.push({
      id: `sp_${item.id}`,
      title: item.name || 'Sem título',
      artist: artists || 'Artista Spotify',
      album: item.album?.name || 'Spotify',
      durationMs: item.duration_ms || 180000,
      source: 'spotify',
      sourceUri: item.preview_url || item.uri || `spotify:track:${item.id}`,
      artworkUrl: images[1]?.url || images[0]?.url || null,
      accentColorValue: 0xFF1DB954,
    });
  }

  return {
    name: data.name || 'Playlist Spotify',
    description: (data.description || 'Importada do Spotify').replace(/<[^>]+>/g, ''),
    source: 'spotify',
    tracks,
  };
}

async function importTracksFromTextList(lines = []) {
  const cleanLines = lines
    .map((l) => String(l || '').trim())
    .filter((l) => l.length >= 2)
    .slice(0, 50);

  const tracks = [];
  const seen = new Set();

  // Process in small batches of 5 to stay fast and polite to Deezer public API
  for (let i = 0; i < cleanLines.length; i += 5) {
    const batch = cleanLines.slice(i, i + 5);
    const resolved = await Promise.all(
      batch.map((q) => searchStudioCatalog(q, 1).then((r) => r[0] || null).catch(() => null)),
    );
    for (const track of resolved) {
      if (track && !seen.has(track.id)) {
        seen.add(track.id);
        tracks.push(track);
      }
    }
  }
  return tracks;
}

function parseLrcLines(lrc = '') {
  const lines = [];
  const regex = /\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)/;
  for (const raw of String(lrc).split(/\r?\n/)) {
    const m = regex.exec(raw.trim());
    if (!m) continue;
    const min = Number(m[1]);
    const sec = Number(m[2]);
    const fracRaw = (m[3] || '0').padEnd(3, '0').slice(0, 3);
    const ms = min * 60000 + sec * 1000 + Number(fracRaw);
    const text = (m[4] || '').trim();
    if (text) lines.push({ timeMs: ms, text });
  }
  lines.sort((a, b) => a.timeMs - b.timeMs);
  return lines;
}

async function fetchSyncedLyrics(title, artist, album = '', durationSec = 0) {
  const cacheKey = `${normalizeText(artist)}::${normalizeText(title)}`;
  const cached = lyricsCache.get(cacheKey);
  if (cached && Date.now() < cached.expiresAt) {
    return cached.payload;
  }

  let data = null;

  // 1. Exact match via LRCLIB /api/get
  try {
    const getUrl = new URL('https://lrclib.net/api/get');
    getUrl.searchParams.set('track_name', title);
    getUrl.searchParams.set('artist_name', artist);
    if (album && album.toLowerCase() !== 'single') {
      getUrl.searchParams.set('album_name', album);
    }
    if (durationSec > 20) {
      getUrl.searchParams.set('duration', String(Math.round(durationSec)));
    }
    const resp = await fetch(getUrl, {
      headers: { 'User-Agent': 'ZynkMusic/1.0' },
    });
    if (resp.ok) {
      data = await resp.json();
    }
  } catch (_) {}

  // 2. Fallback to LRCLIB /api/search with STRICT title + artist validation
  // so we never display lyrics from an unrelated song!
  if (!data || (!data.syncedLyrics && !data.plainLyrics)) {
    try {
      const cleanTitle = title.replace(/\s*\([^)]*\)\s*/g, ' ').trim();
      const normReqTitle = normalizeText(cleanTitle);
      const normReqArtist = normalizeText(artist);
      const reqTitleTokens = normReqTitle.split(' ').filter((w) => w.length >= 2);
      const reqArtistTokens = normReqArtist.split(' ').filter((w) => w.length >= 3);

      const searchUrl = new URL('https://lrclib.net/api/search');
      searchUrl.searchParams.set('track_name', cleanTitle);
      if (artist.trim()) searchUrl.searchParams.set('artist_name', artist.trim());

      let list = [];
      const resp = await fetch(searchUrl, {
        headers: { 'User-Agent': 'ZynkMusic/1.0' },
      });
      if (resp.ok) {
        const parsed = await resp.json();
        if (Array.isArray(parsed)) list = parsed;
      }

      if (list.length === 0) {
        const broadUrl = new URL('https://lrclib.net/api/search');
        broadUrl.searchParams.set('q', `${cleanTitle} ${artist}`.trim());
        const resp2 = await fetch(broadUrl, {
          headers: { 'User-Agent': 'ZynkMusic/1.0' },
        });
        if (resp2.ok) {
          const parsed2 = await resp2.json();
          if (Array.isArray(parsed2)) list = parsed2;
        }
      }

      const validMatches = list
        .filter((item) => item && (item.syncedLyrics || item.plainLyrics))
        .map((item) => {
          const candTitle = normalizeText(
            String(item.trackName || '').replace(/\s*\([^)]*\)\s*/g, ' '),
          );
          const candArtist = normalizeText(String(item.artistName || ''));

          const titleExact =
            candTitle === normReqTitle ||
            candTitle.includes(normReqTitle) ||
            normReqTitle.includes(candTitle);
          const titleTokenRatio =
            reqTitleTokens.length > 0
              ? reqTitleTokens.filter((t) => candTitle.includes(t)).length /
                reqTitleTokens.length
              : 0;

          const artistMatches =
            normReqArtist.length > 0 &&
            (candArtist.includes(normReqArtist) ||
              normReqArtist.includes(candArtist) ||
              (reqArtistTokens.length > 0 &&
                reqArtistTokens.some((t) => candArtist.includes(t))));

          // Reject if title doesn't match the requested song!
          if (!titleExact && titleTokenRatio < 0.75) {
            return { item, score: -100 };
          }
          // Reject if neither artist matches nor title is an exact multi-word match
          if (!artistMatches && (!titleExact || reqTitleTokens.length < 2)) {
            return { item, score: -100 };
          }

          let score = 0;
          if (titleExact) score += 20;
          score += Math.round(titleTokenRatio * 12);
          if (artistMatches) score += 25;
          if (item.syncedLyrics) score += 10;
          if (durationSec > 20 && item.duration) {
            const diff = Math.abs(Number(item.duration) - durationSec);
            if (diff <= 12) score += 12;
            else if (diff > 45) score -= 12;
          }
          return { item, score };
        })
        .filter((entry) => entry.score > 0)
        .sort((a, b) => b.score - a.score);

      if (validMatches.length > 0) {
        data = validMatches[0].item;
      }
    } catch (_) {}
  }

  const synced = data?.syncedLyrics ? parseLrcLines(data.syncedLyrics) : [];
  const plain = (data?.plainLyrics || '').trim();
  const payload = {
    found: synced.length > 0 || plain.length > 0,
    synced,
    plain,
    instrumental: Boolean(data?.instrumental),
  };

  lyricsCache.set(cacheKey, {
    payload,
    expiresAt: Date.now() + CACHE_TTL_MS * 24,
  });
  return payload;
}

function generateJamCode() {
  const digits = Math.floor(1000 + Math.random() * 9000);
  return `ZYNK-${digits}`;
}

function cleanupStaleJamRooms() {
  const cutoff = Date.now() - 1000 * 60 * 60 * 4; // 4 hours
  for (const [code, room] of jamRooms.entries()) {
    if (room.updatedAt < cutoff) {
      jamRooms.delete(code);
    }
  }
}

const JAM_MEMBER_TIMEOUT_MS = 12000; // Auto-remove members 12s after closing app

function pruneInactiveJamMembers(room) {
  const now = Date.now();
  let changed = false;
  for (const [id, m] of room.memberMap.entries()) {
    if (now - (m.lastSeenMs || 0) > JAM_MEMBER_TIMEOUT_MS) {
      room.memberMap.delete(id);
      changed = true;
    }
  }
  // If host dropped out and another member is still active, promote next member
  if (room.memberMap.size > 0 && !room.memberMap.has(room.hostId)) {
    const nextHost = room.memberMap.values().next().value;
    if (nextHost) {
      room.hostId = nextHost.id;
      room.hostName = nextHost.name;
      nextHost.isHost = true;
      changed = true;
    }
  }
  if (changed) {
    room.version += 1;
    room.updatedAt = now;
  }
}

function serializeJamRoom(room) {
  pruneInactiveJamMembers(room);
  const now = Date.now();
  const memberProfiles = [...room.memberMap.values()].map((m) => ({
    id: m.id,
    name: m.name,
    photoUrl: m.photoUrl || null,
    isHost: m.id === room.hostId,
  }));
  // Extrapolate live position strictly on the SERVER clock so clients with
  // clock skew (ahead or behind Render UTC) NEVER enter a rewind/seek loop!
  // Keeping stateTimestampMs null makes already-installed v1.1.0 clients fall
  // back to elapsedMs = 0 and trust this exact server-extrapolated positionMs.
  const basePos = Math.max(0, Number(room.positionMs || 0));
  const elapsedMs = room.isPlaying
    ? Math.max(0, now - (room.stateTimestampMs || now))
    : 0;
  const maxDur = Number(room.currentTrack?.durationMs || 0);
  const livePositionMs =
    maxDur > 0 ? Math.min(basePos + elapsedMs, maxDur) : basePos + elapsedMs;
  return {
    code: room.code,
    hostId: room.hostId,
    hostName: room.hostName,
    members: memberProfiles.map((m) => m.name),
    memberProfiles,
    currentTrack: room.currentTrack,
    isPlaying: room.isPlaying,
    positionMs: livePositionMs,
    livePositionMs,
    stateTimestampMs: null,
    serverNowMs: now,
    sharedQueue: room.sharedQueue,
    version: room.version,
  };
}

function getPublicBaseUrl(req) {
  if (PUBLIC_BASE_URL) return PUBLIC_BASE_URL;
  const protoHeader = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim();
  const host = String(req.headers['x-forwarded-host'] || req.headers.host || `127.0.0.1:${PORT}`).split(',')[0].trim();
  const isLocal = host.startsWith('127.0.0.1') || host.startsWith('localhost');
  const proto = protoHeader || (isLocal ? 'http' : 'https');
  return `${proto}://${host}`;
}

function cleanupStaleGoogleSessions() {
  const cutoff = Date.now() - 1000 * 60 * 10;
  for (const [k, v] of googleAuthSessions.entries()) {
    if ((v.createdAt || 0) < cutoff) googleAuthSessions.delete(k);
  }
}

function escapeHtml(str = '') {
  return String(str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function renderAuthCallbackHtml({ ok, title, subtitle }) {
  const accent = ok ? '#00E5FF' : '#FF3B5C';
  const icon = ok ? '✓' : '✕';
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Zynk Music — Login</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: radial-gradient(circle at top left, rgba(0,229,255,0.18), transparent 45%),
                  radial-gradient(circle at bottom right, rgba(157,107,255,0.20), transparent 45%),
                  #080B12;
      color: #F8FAFC;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      padding: 24px;
    }
    .card {
      max-width: 440px;
      width: 100%;
      background: rgba(16, 22, 36, 0.94);
      border: 1px solid rgba(255, 255, 255, 0.1);
      border-radius: 24px;
      padding: 36px 28px;
      text-align: center;
      box-shadow: 0 24px 60px rgba(0,0,0,0.45);
    }
    .badge {
      width: 68px;
      height: 68px;
      border-radius: 20px;
      margin: 0 auto 20px;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: 32px;
      font-weight: 800;
      color: #080B12;
      background: ${accent};
      box-shadow: 0 0 28px ${accent}55;
    }
    h1 { font-size: 22px; margin-bottom: 10px; letter-spacing: -0.3px; }
    p { font-size: 14.5px; line-height: 1.5; color: #94A3B8; margin-bottom: 22px; }
    .hint {
      display: inline-block;
      padding: 10px 16px;
      border-radius: 999px;
      background: rgba(255,255,255,0.06);
      color: #E2E8F0;
      font-size: 13px;
      font-weight: 600;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">${icon}</div>
    <h1>${escapeHtml(title)}</h1>
    <p>${escapeHtml(subtitle)}</p>
    <div class="hint">Você já pode fechar esta aba e voltar para o Zynk Music.</div>
  </div>
  ${ok ? '<script>setTimeout(() => { try { window.close(); } catch (_) {} }, 1800);</script>' : ''}
</body>
</html>`;
}

function loadDiskBackups() {
  try {
    if (!fs.existsSync(BACKUPS_FILE)) return {};
    const parsed = JSON.parse(fs.readFileSync(BACKUPS_FILE, 'utf8'));
    return parsed && typeof parsed === 'object' ? parsed : {};
  } catch (_) {
    return {};
  }
}

function saveDiskBackups(obj) {
  try {
    fs.writeFileSync(BACKUPS_FILE, JSON.stringify(obj), 'utf8');
  } catch (_) {}
}

function sendJson(res, statusCode, payload) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
  });
  res.end(JSON.stringify(payload));
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    });
    res.end();
    return;
  }

  const url = new URL(req.url || '/', `http://127.0.0.1:${PORT}`);

  try {
    if (url.pathname === '/' && req.method === 'GET') {
      const htmlPath = path.join(WEBSITE_DIR, 'index.html');
      if (fs.existsSync(htmlPath)) {
        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(fs.readFileSync(htmlPath));
        return;
      }
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end('<h1>Zynk Music</h1><p><a href="/privacy">Política de Privacidade</a></p>');
      return;
    }

    if (url.pathname === '/styles.css' && req.method === 'GET') {
      const cssPath = path.join(WEBSITE_DIR, 'styles.css');
      if (fs.existsSync(cssPath)) {
        res.writeHead(200, { 'Content-Type': 'text/css; charset=utf-8' });
        res.end(fs.readFileSync(cssPath));
        return;
      }
    }

    if (url.pathname === '/app.js' && req.method === 'GET') {
      const jsPath = path.join(WEBSITE_DIR, 'app.js');
      if (fs.existsSync(jsPath)) {
        res.writeHead(200, { 'Content-Type': 'application/javascript; charset=utf-8' });
        res.end(fs.readFileSync(jsPath));
        return;
      }
    }

    if (url.pathname === '/assets/zynk_icon.png' && req.method === 'GET') {
      if (fs.existsSync(ICON_FILE)) {
        res.writeHead(200, {
          'Content-Type': 'image/png',
          'Cache-Control': 'public, max-age=86400',
        });
        res.end(fs.readFileSync(ICON_FILE));
        return;
      }
    }

    if (url.pathname === '/api/releases' && req.method === 'GET') {
      const now = Date.now();
      if (githubReleasesListCache && now < githubReleasesListCache.expiresAt) {
        sendJson(res, 200, githubReleasesListCache.payload);
        return;
      }

      let releases = [];
      if (GITHUB_REPO) {
        try {
          const ghResp = await fetch(
            `https://api.github.com/repos/${GITHUB_REPO}/releases?per_page=15`,
            {
              headers: {
                Accept: 'application/vnd.github+json',
                'User-Agent': 'ZynkMusic-Web/1.0',
              },
            },
          );
          if (ghResp.ok) {
            const list = await ghResp.json();
            if (Array.isArray(list)) {
              releases = list
                .filter((r) => r && !r.draft)
                .map((rel) => {
                  const assets = Array.isArray(rel.assets) ? rel.assets : [];
                  const winSetup = assets.find((a) =>
                    /setup.*\.exe$/i.test(String(a.name || '')),
                  );
                  const winExe = assets.find((a) =>
                    /\.exe$/i.test(String(a.name || '')),
                  );
                  const winZip = assets.find((a) =>
                    /windows.*\.zip$/i.test(String(a.name || '')),
                  );
                  const apk = assets.find((a) =>
                    /\.apk$/i.test(String(a.name || '')),
                  );
                  const winAsset = winSetup || winExe || winZip || null;
                  const cleanVer = String(rel.tag_name || '')
                    .replace(/^v/i, '')
                    .trim();
                  return {
                    tag: String(rel.tag_name || ''),
                    version: cleanVer || String(rel.tag_name || ''),
                    title: String(rel.name || `Zynk Music ${rel.tag_name || ''}`).trim(),
                    notes: String(rel.body || '').trim(),
                    publishedAt: rel.published_at || null,
                    htmlUrl: rel.html_url || `https://github.com/${GITHUB_REPO}/releases`,
                    windowsUrl: winAsset?.browser_download_url || null,
                    windowsName: winAsset?.name || null,
                    windowsSizeBytes: winAsset?.size || 0,
                    androidUrl: apk?.browser_download_url || null,
                    androidName: apk?.name || null,
                    androidSizeBytes: apk?.size || 0,
                  };
                });
            }
          }
        } catch (_) {}
      }

      const payload = {
        repo: GITHUB_REPO,
        releasesUrl: `https://github.com/${GITHUB_REPO}/releases`,
        latest: releases[0] || null,
        releases,
      };
      githubReleasesListCache = {
        payload,
        expiresAt: now + 1000 * 60 * 5,
      };
      sendJson(res, 200, payload);
      return;
    }

    if (url.pathname === '/privacy' && req.method === 'GET') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(`<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Política de Privacidade — Zynk Music</title>
  <style>
    body { margin:0; background:#080B12; color:#E2E8F0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; padding:36px 20px; line-height:1.65; }
    .wrap { max-width:700px; margin:0 auto; background:#101624; border:1px solid rgba(255,255,255,0.1); border-radius:20px; padding:32px; }
    h1 { color:#00E5FF; margin-top:0; }
    h2 { color:#F8FAFC; font-size:18px; margin-top:24px; }
    p { color:#94A3B8; }
  </style>
</head>
<body>
  <div class="wrap">
    <h1>Política de Privacidade — Zynk Music</h1>
    <p>O Zynk Music é um aplicativo de música de uso pessoal e entre amigos.</p>
    <h2>1. Dados coletados no Login com Google</h2>
    <p>Ao entrar com sua conta Google, o Zynk Music acessa apenas seu nome de exibição, endereço de e-mail e foto de perfil pública (escopos básicos openid, email e profile) para identificar sua conta e sincronizar suas playlists e histórico pessoal.</p>
    <h2>2. Uso e compartilhamento</h2>
    <p>Seus dados nunca são vendidos nem compartilhados com terceiros. Eles são usados exclusivamente para personalizar seu perfil no aplicativo, sincronizar sua biblioteca e exibir seu nome nas salas do Zynk Jam.</p>
    <h2>3. Exclusão de dados</h2>
    <p>Você pode sair da sua conta a qualquer momento em Ajustes no aplicativo ou solicitar a remoção do seu backup pelo e-mail de contato do desenvolvedor.</p>
  </div>
</body>
</html>`);
      return;
    }

    if (url.pathname === '/health') {
      sendJson(res, 200, {
        ok: true,
        service: 'zynk-music-backend',
        studioCatalog: true,
        spotifyConfigured: Boolean(SPOTIFY_CLIENT_ID && SPOTIFY_CLIENT_SECRET),
        youtubeConfigured: Boolean(YOUTUBE_API_KEY),
        googleAuthConfigured: Boolean(GOOGLE_CLIENT_ID && GOOGLE_CLIENT_SECRET),
        cloudSyncReady: true,
        latestVersion: APP_LATEST_VERSION,
        latestBuild: APP_LATEST_BUILD,
        cachedTracks: resolveCache.size,
        blockedVideos: blockedVideoIds.size,
      });
      return;
    }
        // ZYNK-GUARD: NÃO REMOVER. Endpoints da Rota B (stream proxy).
    // ZYNK-LOCK: só ativa com ENABLE_STREAM_PROXY=true. Token single-use TTL 60s.
        // ZYNK-GUARD: Rota B usando Piped -> Invidious -> Cobalt como fallback triplo
    if (url.pathname === '/api/piped-audio') {
      const videoId = url.searchParams.get('videoId');
      if (!videoId) return sendJson(res, 400, { error: 'videoId required' });

      // 1. Tenta Piped
      const pipedInstances = [
        'https://pipedapi.kavin.rocks',
        'https://pipedapi.adminforge.de',
        'https://api.piped.yt',
        'https://pipedapi.reallyaweso.me',
        'https://piped-api.privacy.com.de'
      ];

      for (const instance of pipedInstances) {
        try {
          const pipedRes = await fetch(`${instance}/streams/${videoId}`, { 
            headers: { 'User-Agent': 'Mozilla/5.0' },
            signal: AbortSignal.timeout(6000) // 6s por instância
          });
          
          if (pipedRes.ok) {
            const data = await pipedRes.json();
            const audioStreams = data?.audioStreams || [];
            const bestAudio = audioStreams.find(a => a.mimeType.includes('mp4')) || audioStreams[0];
            if (bestAudio && bestAudio.url) {
              console.log(`[Audio] Sucesso via Piped (${instance})`);
              return sendJson(res, 200, { url: bestAudio.url, source: 'piped' });
            }
          }
        } catch (err) {}
      }

      // 2. Tenta Invidious
      const invidiousInstances = [
        'https://inv.nadeko.net',
        'https://invidious.nerdvpn.de',
        'https://yewtu.be',
        'https://vid.puffyan.us'
      ];

      for (const instance of invidiousInstances) {
        try {
          const invRes = await fetch(`${instance}/api/v1/videos/${videoId}`, { 
            headers: { 'User-Agent': 'Mozilla/5.0' },
            signal: AbortSignal.timeout(6000)
          });
          
          if (invRes.ok) {
            const data = await invRes.json();
            const formats = data?.adaptiveFormats || [];
            const audioFormats = formats.filter(f => f.type.startsWith('audio/'));
            if (audioFormats.length > 0) {
              audioFormats.sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
              console.log(`[Audio] Sucesso via Invidious (${instance})`);
              return sendJson(res, 200, { url: audioFormats[0].url, source: 'invidious' });
            }
          }
        } catch (err) {}
      }

      // 3. Tenta Cobalt (API pública)
      try {
        const cobaltRes = await fetch('https://api.cobalt.tools/api/json', {
          method: 'POST',
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json'
          },
          body: JSON.stringify({
            url: `https://www.youtube.com/watch?v=${videoId}`,
            vQuality: 'audio_only'
          }),
          signal: AbortSignal.timeout(8000)
        });
        
        if (cobaltRes.ok) {
          const data = await cobaltRes.json();
          if (data.status === 'stream' || data.status === 'redirect') {
            console.log(`[Audio] Sucesso via Cobalt`);
            return sendJson(res, 200, { url: data.url, source: 'cobalt' });
          }
        }
      } catch (err) {}

      // Se tudo falhar
      console.log(`[Audio] Todas as instâncias falharam para o vídeo ${videoId}`);
      return sendJson(res, 404, { error: 'Nenhum servidor conseguiu extrair o áudio.' });
    }

                                if (url.pathname.startsWith('/api/stream-audio/')) {
      if (!ENABLE_STREAM_PROXY) {
        sendJson(res, 404, { error: 'disabled' });
        return;
      }
      const ip = req.socket.remoteAddress ?? '?';
      if (!checkStreamRateLimit(ip)) {
        sendJson(res, 429, { error: 'rate limited' });
        return;
      }
      const videoId = url.pathname.split('/').pop() || '';
      const token = (url.searchParams.get('token') || '').trim();
      if (consumeStreamToken(token) !== videoId) {
        sendJson(res, 403, { error: 'bad token' });
        return;
      }

      const { spawn } = await import('node:child_process');
            const ytdlp = spawn(ytdlpPath, [
        '-f', 'ba[ext=m4a]/ba', 
        '-g', 
        '--no-warnings', 
        '--no-playlist',
        '--extractor-args', 'youtube:player_client=android',
        videoId
      ]);
      
      let out = '';
      let errOut = ''; // NOVO
      let isDone = false;

      const timeout = setTimeout(() => {
        if (!isDone && !ytdlp.killed) {
          ytdlp.kill('SIGKILL');
          if (!res.headersSent) sendJson(res, 504, { error: 'yt-dlp timeout' });
        }
      }, 15000);

      req.on('close', () => {
        clearTimeout(timeout);
        if (!ytdlp.killed) ytdlp.kill('SIGKILL');
      });

      ytdlp.stdout.on('data', (d) => { out += d; });
      ytdlp.stderr.on('data', (d) => { errOut += d; }); // NOVO
      
      ytdlp.on('close', (code) => {
        isDone = true;
        clearTimeout(timeout);
        if (code !== 0 || !out.trim()) {
          if (!res.headersSent) {
            // NOVO: Retorna o erro exato do yt-dlp
            sendJson(res, 502, { 
              error: 'extract failed', 
              details: errOut.slice(0, 800) 
            });
          }
          return;
        }
        if (!res.headersSent) {
          res.writeHead(302, { Location: out.trim().split('\n')[0] });
          res.end();
        }
      });
      
      ytdlp.on('error', () => {
        isDone = true;
        clearTimeout(timeout);
        if (!res.headersSent) sendJson(res, 502, { error: 'yt-dlp not installed' });
      });
      
      return;
    }
        // ZYNK-GUARD: NÃO REMOVER. Catálogo Spotify (metadata, sem Premium).
    // ZYNK-LOCK: áudio continua vindo do YouTube via /api/resolve-youtube.
    if (url.pathname === '/api/spotify/search') {
      const q = (url.searchParams.get('q') || '').trim();
      if (!q) {
        sendJson(res, 400, { error: 'q required' });
        return;
      }
      const tracks = await searchSpotify(q, 10);
      sendJson(res, 200, { tracks });
      return;
    }
    // --- CONTINUOUS APP VERSION / UPDATES (AUTO GITHUB RELEASES + PATCH NOTES) ---
    if (url.pathname === '/api/app-version') {
      const now = Date.now();
      if (githubReleaseCache && now < githubReleaseCache.expiresAt) {
        sendJson(res, 200, githubReleaseCache.payload);
        return;
      }

      let payload = {
        version: APP_LATEST_VERSION,
        buildNumber: APP_LATEST_BUILD,
        releaseTitle: `Zynk Music v${APP_LATEST_VERSION}`,
        windowsDownloadUrl: APP_WINDOWS_URL,
        androidDownloadUrl: APP_ANDROID_URL,
        releasePageUrl: `https://github.com/${GITHUB_REPO}/releases`,
        releaseNotes: APP_RELEASE_NOTES,
        publishedAt: null,
      };

      if (GITHUB_REPO) {
        try {
          const ghResp = await fetch(
            `https://api.github.com/repos/${GITHUB_REPO}/releases/latest`,
            {
              headers: {
                Accept: 'application/vnd.github+json',
                'User-Agent': 'ZynkMusic-Updater/1.0',
              },
            },
          );
          if (ghResp.ok) {
            const rel = await ghResp.json();
            const rawTag = String(rel.tag_name || '').trim();
            const cleanVer = rawTag.replace(/^v/i, '').trim() || APP_LATEST_VERSION;
            const assets = Array.isArray(rel.assets) ? rel.assets : [];

            const winSetup = assets.find((a) =>
              /setup.*\.exe$/i.test(String(a.name || '')),
            );
            const winExe = assets.find((a) =>
              /\.exe$/i.test(String(a.name || '')),
            );
            const winZip = assets.find((a) =>
              /windows.*\.zip$/i.test(String(a.name || '')),
            );
            const apkAsset = assets.find((a) =>
              /\.apk$/i.test(String(a.name || '')),
            );

            payload = {
              version: cleanVer,
              buildNumber: APP_LATEST_BUILD,
              releaseTitle: String(rel.name || `Zynk Music v${cleanVer}`).trim(),
              windowsDownloadUrl:
                winSetup?.browser_download_url ||
                winExe?.browser_download_url ||
                winZip?.browser_download_url ||
                rel.html_url ||
                APP_WINDOWS_URL,
              androidDownloadUrl:
                apkAsset?.browser_download_url ||
                rel.html_url ||
                APP_ANDROID_URL,
              releasePageUrl: rel.html_url || `https://github.com/${GITHUB_REPO}/releases`,
              releaseNotes: String(rel.body || '').trim() || APP_RELEASE_NOTES,
              publishedAt: rel.published_at || null,
            };
          }
        } catch (_) {}
      }

      githubReleaseCache = {
        payload,
        expiresAt: now + 1000 * 60 * 5, // 5 min cache
      };
      sendJson(res, 200, payload);
      return;
    }

    // --- REAL GOOGLE OAUTH 2.0 (GMAIL) ---
    if (url.pathname === '/api/auth/google/start' && req.method === 'POST') {
      cleanupStaleGoogleSessions();
      if (!GOOGLE_CLIENT_ID || !GOOGLE_CLIENT_SECRET) {
        sendJson(res, 503, {
          error: 'Login com Google ainda não está ativado no servidor. Configure GOOGLE_CLIENT_ID e GOOGLE_CLIENT_SECRET.',
        });
        return;
      }

      const state = crypto.randomBytes(24).toString('hex');
      const baseUrl = getPublicBaseUrl(req);
      const redirectUri = `${baseUrl}/api/auth/google/callback`;

      googleAuthSessions.set(state, {
        status: 'pending',
        redirectUri,
        createdAt: Date.now(),
      });

      const googleUrl = new URL('https://accounts.google.com/o/oauth2/v2/auth');
      googleUrl.searchParams.set('client_id', GOOGLE_CLIENT_ID);
      googleUrl.searchParams.set('redirect_uri', redirectUri);
      googleUrl.searchParams.set('response_type', 'code');
      googleUrl.searchParams.set('scope', 'openid email profile');
      googleUrl.searchParams.set('access_type', 'online');
      googleUrl.searchParams.set('prompt', 'select_account');
      googleUrl.searchParams.set('state', state);

      sendJson(res, 200, {
        state,
        authUrl: googleUrl.toString(),
        callbackUrl: redirectUri,
      });
      return;
    }

    if (url.pathname === '/api/auth/google/callback' && req.method === 'GET') {
      const code = (url.searchParams.get('code') || '').trim();
      const state = (url.searchParams.get('state') || '').trim();
      const oauthError = (url.searchParams.get('error') || '').trim();

      const session = state ? googleAuthSessions.get(state) : null;
      if (!session) {
        res.writeHead(400, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(
          renderAuthCallbackHtml({
            ok: false,
            title: 'Sessão de login expirada',
            subtitle: 'Volte ao Zynk Music e clique em "Continuar com Google" novamente.',
          }),
        );
        return;
      }

      if (oauthError || !code) {
        session.status = 'error';
        session.error = oauthError === 'access_denied'
          ? 'Login cancelado na tela do Google.'
          : `Google retornou erro: ${oauthError || 'código ausente'}`;
        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(
          renderAuthCallbackHtml({
            ok: false,
            title: 'Login cancelado',
            subtitle: session.error,
          }),
        );
        return;
      }

      try {
        const tokenResp = await fetch('https://oauth2.googleapis.com/token', {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: new URLSearchParams({
            code,
            client_id: GOOGLE_CLIENT_ID,
            client_secret: GOOGLE_CLIENT_SECRET,
            redirect_uri: session.redirectUri,
            grant_type: 'authorization_code',
          }),
        });
        const tokenData = await tokenResp.json();
        if (!tokenResp.ok || !tokenData.access_token) {
          throw new Error(
            tokenData.error_description || tokenData.error || 'Falha ao validar código no Google.',
          );
        }

        const userResp = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
          headers: { Authorization: `Bearer ${tokenData.access_token}` },
        });
        const userInfo = await userResp.json();
        if (!userResp.ok || !userInfo.email) {
          throw new Error('Não foi possível obter os dados da conta Google.');
        }

        const sub = String(userInfo.sub || crypto.createHash('sha256').update(userInfo.email).digest('hex').slice(0, 20));
        const user = {
          id: `google_${sub}`,
          displayName: String(userInfo.name || userInfo.given_name || userInfo.email.split('@')[0]).trim(),
          email: String(userInfo.email).trim(),
          photoUrl: userInfo.picture ? String(userInfo.picture).trim() : null,
          authMethod: 'google',
          createdAt: new Date().toISOString(),
        };

        session.status = 'done';
        session.user = user;
        session.createdAt = Date.now();

        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(
          renderAuthCallbackHtml({
            ok: true,
            title: `Bem-vindo, ${user.displayName}!`,
            subtitle: `Conta ${user.email} conectada com sucesso ao Zynk Music.`,
          }),
        );
      } catch (err) {
        session.status = 'error';
        session.error = err.message || 'Falha na autenticação Google.';
        res.writeHead(500, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(
          renderAuthCallbackHtml({
            ok: false,
            title: 'Erro ao conectar com o Google',
            subtitle: session.error,
          }),
        );
      }
      return;
    }

    if (url.pathname.startsWith('/api/auth/google/poll/') && req.method === 'GET') {
      cleanupStaleGoogleSessions();
      const state = url.pathname.replace('/api/auth/google/poll/', '').trim();
      const session = googleAuthSessions.get(state);
      if (!session) {
        sendJson(res, 404, { status: 'expired', error: 'Sessão de login expirada.' });
        return;
      }
      if (session.status === 'done') {
        const user = session.user;
        googleAuthSessions.delete(state);
        sendJson(res, 200, { status: 'done', user });
        return;
      }
      if (session.status === 'error') {
        const error = session.error || 'Falha ao autenticar com o Google.';
        googleAuthSessions.delete(state);
        sendJson(res, 200, { status: 'error', error });
        return;
      }
      sendJson(res, 200, { status: 'pending' });
      return;
    }

    // --- ZERO-CONFIG CLOUD BACKUP / RESTORE (TIED TO LOGGED-IN ACCOUNT) ---
    if (url.pathname === '/api/sync/backup' && req.method === 'POST') {
      const body = await readJsonBody(req);
      const userKey = String(body.userKey || '').trim();
      if (!userKey) {
        sendJson(res, 400, { error: 'Conta não identificada para backup.' });
        return;
      }

      const payload = {
        user_key: userKey,
        display_name: String(body.displayName || 'Usuário'),
        tracks_json: Array.isArray(body.tracks) ? body.tracks : [],
        playlists_json: Array.isArray(body.playlists) ? body.playlists : [],
        play_events_json: Array.isArray(body.playEvents) ? body.playEvents.slice(0, 500) : [],
        updated_at: new Date().toISOString(),
      };

      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        const resp = await fetch(
          `${SUPABASE_URL}/rest/v1/zynk_user_backups?on_conflict=user_key`,
          {
            method: 'POST',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              'Content-Type': 'application/json',
              Prefer: 'resolution=merge-duplicates',
            },
            body: JSON.stringify(payload),
          },
        );
        if (!resp.ok) {
          const text = await resp.text().catch(() => '');
          sendJson(res, 502, { error: `Falha ao salvar na nuvem: ${text || resp.status}` });
          return;
        }
      } else {
        const all = loadDiskBackups();
        all[userKey] = payload;
        saveDiskBackups(all);
      }

      sendJson(res, 200, {
        ok: true,
        tracks: payload.tracks_json.length,
        playlists: payload.playlists_json.length,
        events: payload.play_events_json.length,
        updatedAt: payload.updated_at,
      });
      return;
    }

    if (url.pathname === '/api/sync/restore' && req.method === 'GET') {
      const userKey = (url.searchParams.get('userKey') || '').trim();
      if (!userKey) {
        sendJson(res, 400, { error: 'Conta não identificada para restauração.' });
        return;
      }

      let row = null;
      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        const qUrl = new URL(`${SUPABASE_URL}/rest/v1/zynk_user_backups`);
        qUrl.searchParams.set('user_key', `eq.${userKey}`);
        qUrl.searchParams.set('select', '*');
        const resp = await fetch(qUrl, {
          headers: {
            apikey: SUPABASE_ANON_KEY,
            Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
          },
        });
        if (resp.ok) {
          const rows = await resp.json();
          if (Array.isArray(rows) && rows.length > 0) row = rows[0];
        }
      } else {
        const all = loadDiskBackups();
        row = all[userKey] || null;
      }

      if (!row) {
        sendJson(res, 404, { error: 'Nenhum backup salvo na nuvem para esta conta ainda.' });
        return;
      }

      sendJson(res, 200, {
        tracks: row.tracks_json || [],
        playlists: row.playlists_json || [],
        playEvents: row.play_events_json || [],
        updatedAt: row.updated_at || null,
      });
      return;
    }

    if (url.pathname === '/api/report-blocked') {
      const badId = (url.searchParams.get('videoId') || '').trim();
      const code = Number(url.searchParams.get('code') || 0);
      // Only permanently blacklist true copyright/owner embed blocks (101 / 150),
      // never transient WebView/referrer glitches (153 / 100)!
      if (badId && (code === 101 || code === 150)) {
        blockedVideoIds.add(badId);
        // Remove blocked ID from any cached candidate list
        for (const entry of resolveCache.values()) {
          if (Array.isArray(entry.candidates)) {
            entry.candidates = entry.candidates.filter((id) => id !== badId);
          }
        }
        scheduleSaveDiskCache();
      }
      sendJson(res, 200, { ok: true, blockedCount: blockedVideoIds.size });
      return;
    }

    if (url.pathname === '/api/preview') {
      const title = (url.searchParams.get('title') || '').trim();
      const artist = (url.searchParams.get('artist') || '').trim();
      if (!title) {
        sendJson(res, 400, { error: 'Parâmetro title obrigatório.' });
        return;
      }
      const matches = await searchStudioCatalog(`${artist} ${title}`.trim(), 5).catch(() => []);
      const found = matches.find(
        (t) => t.sourceUri && t.sourceUri.startsWith('http'),
      );
      sendJson(res, 200, {
        previewUrl: found?.sourceUri || null,
        youtubeSearchUrl: `https://www.youtube.com/results?search_query=${encodeURIComponent(`${artist} ${title}`.trim())}`,
      });
      return;
    }

    if (url.pathname === '/api/lyrics') {
      const title = (url.searchParams.get('title') || '').trim();
      const artist = (url.searchParams.get('artist') || '').trim();
      const album = (url.searchParams.get('album') || '').trim();
      const durationSec = Number(url.searchParams.get('durationSec') || 0);
      if (!title) {
        sendJson(res, 400, { error: 'Parâmetro title obrigatório.' });
        return;
      }
      const payload = await fetchSyncedLyrics(title, artist, album, durationSec);
      sendJson(res, 200, payload);
      return;
    }

    // --- ZYNK JAM (LISTEN TOGETHER ROOMS WITH AVATARS & REAL PRESENCE) ---
    if (url.pathname === '/api/jam/create' && req.method === 'POST') {
      cleanupStaleJamRooms();
      const body = await readJsonBody(req);
      const hostName = String(body.hostName || 'Anfitrião').trim() || 'Anfitrião';
      const hostId = String(body.hostId || `u_${hostName.toLowerCase()}`).trim();
      const hostPhotoUrl = body.hostPhotoUrl ? String(body.hostPhotoUrl).trim() : null;
      let code = generateJamCode();
      while (jamRooms.has(code)) code = generateJamCode();

      const now = Date.now();
      const memberMap = new Map();
      memberMap.set(hostId, {
        id: hostId,
        name: hostName,
        photoUrl: hostPhotoUrl,
        isHost: true,
        lastSeenMs: now,
      });

      const room = {
        code,
        hostId,
        hostName,
        memberMap,
        currentTrack: body.currentTrack || null,
        isPlaying: Boolean(body.isPlaying),
        positionMs: Number(body.positionMs || 0),
        stateTimestampMs: now,
        sharedQueue: [],
        version: 1,
        updatedAt: now,
      };
      jamRooms.set(code, room);
      sendJson(res, 200, serializeJamRoom(room));
      return;
    }

    if (url.pathname.startsWith('/api/jam/')) {
      const parts = url.pathname.replace('/api/jam/', '').split('/').filter(Boolean);
      const code = (parts[0] || '').toUpperCase().trim();
      const action = parts[1] || '';
      const room = jamRooms.get(code);
      if (!room) {
        sendJson(res, 404, { error: `Sala "${code}" não encontrada ou expirada.` });
        return;
      }

      if (!action && req.method === 'GET') {
        const mId = (url.searchParams.get('memberId') || '').trim();
        const mName = (url.searchParams.get('userName') || '').trim();
        if (mId && room.memberMap.has(mId)) {
          const existing = room.memberMap.get(mId);
          existing.lastSeenMs = Date.now();
          if (mName) existing.name = mName;
        }
        const serialized = serializeJamRoom(room);
        if (room.memberMap.size === 0) {
          jamRooms.delete(code);
          sendJson(res, 404, { error: `Sala "${code}" encerrada.` });
          return;
        }
        sendJson(res, 200, serialized);
        return;
      }

      if (action === 'sync' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const mId = String(body.memberId || '').trim();
        const mName = String(body.userName || '').trim();
        const mPhoto = body.photoUrl !== undefined ? (body.photoUrl ? String(body.photoUrl).trim() : null) : undefined;
        if (mId) {
          const existing = room.memberMap.get(mId);
          if (existing) {
            existing.lastSeenMs = Date.now();
            if (mName) existing.name = mName;
            if (mPhoto !== undefined) existing.photoUrl = mPhoto;
          } else if (mName) {
            room.memberMap.set(mId, {
              id: mId,
              name: mName,
              photoUrl: mPhoto || null,
              isHost: mId === room.hostId,
              lastSeenMs: Date.now(),
            });
          }
        }
        const serialized = serializeJamRoom(room);
        if (room.memberMap.size === 0) {
          jamRooms.delete(code);
          sendJson(res, 404, { error: `Sala "${code}" encerrada.` });
          return;
        }
        sendJson(res, 200, serialized);
        return;
      }

      if (action === 'join' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const userName = String(body.userName || 'Convidado').trim() || 'Convidado';
        const memberId = String(body.memberId || `u_${userName.toLowerCase()}`).trim();
        const photoUrl = body.photoUrl ? String(body.photoUrl).trim() : null;
        room.memberMap.set(memberId, {
          id: memberId,
          name: userName,
          photoUrl,
          isHost: memberId === room.hostId,
          lastSeenMs: Date.now(),
        });
        room.version += 1;
        room.updatedAt = Date.now();
        sendJson(res, 200, serializeJamRoom(room));
        return;
      }

      if (action === 'state' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const now = Date.now();
        const mId = String(body.memberId || room.hostId).trim();
        const existing = room.memberMap.get(mId);
        if (existing) {
          existing.lastSeenMs = now;
          if (body.userName) {
            existing.name = String(body.userName).trim();
            if (mId === room.hostId) room.hostName = existing.name;
          }
          if (body.photoUrl !== undefined) {
            existing.photoUrl = body.photoUrl ? String(body.photoUrl).trim() : null;
          }
        }
        if (mId === room.hostId) {
          const prevTrackId = room.currentTrack?.id || null;
          const nextTrackId = body.currentTrack?.id || prevTrackId;
          const sameTrack = Boolean(prevTrackId && prevTrackId === nextTrackId);
          const incomingPos =
            body.positionMs !== undefined ? Math.max(0, Number(body.positionMs || 0)) : null;

          if (body.currentTrack !== undefined) room.currentTrack = body.currentTrack;
          if (body.isPlaying !== undefined) room.isPlaying = Boolean(body.isPlaying);
          if (incomingPos !== null) {
            // Ignore transient 0ms buffering glitches when the host is already
            // playing mid-song on the same track, so guests never rewind to 0:00.
            const isTransientZero =
              sameTrack &&
              room.isPlaying &&
              room.positionMs > 4000 &&
              incomingPos === 0;
            if (!isTransientZero) {
              room.positionMs = incomingPos;
              room.stateTimestampMs = now;
            }
          } else {
            room.stateTimestampMs = now;
          }
          if (Array.isArray(body.sharedQueue)) room.sharedQueue = body.sharedQueue;
          room.version += 1;
          room.updatedAt = now;
        }
        sendJson(res, 200, serializeJamRoom(room));
        return;
      }

      if (action === 'queue' && req.method === 'POST') {
        const body = await readJsonBody(req);
        if (body.track) {
          room.sharedQueue.push(body.track);
          room.version += 1;
          room.updatedAt = Date.now();
        }
        sendJson(res, 200, serializeJamRoom(room));
        return;
      }

      if (action === 'leave' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const memberId = String(body.memberId || '').trim();
        const userName = String(body.userName || '').trim();
        if (memberId && room.memberMap.has(memberId)) {
          room.memberMap.delete(memberId);
        } else if (userName) {
          for (const [k, v] of room.memberMap.entries()) {
            if (v.name === userName) room.memberMap.delete(k);
          }
        }
        pruneInactiveJamMembers(room);
        room.version += 1;
        room.updatedAt = Date.now();
        if (room.memberMap.size === 0) {
          jamRooms.delete(code);
        }
        sendJson(res, 200, { ok: true });
        return;
      }
    }

    if (url.pathname === '/api/import-playlist') {
      const targetUrl = (url.searchParams.get('url') || '').trim();
      const spToken = (url.searchParams.get('spotifyToken') || '').trim();
      if (!targetUrl) {
        sendJson(res, 400, { error: 'Informe o link de uma playlist do YouTube ou Spotify.' });
        return;
      }

      const ytPlaylistId = extractYouTubePlaylistId(targetUrl);
      if (ytPlaylistId) {
        const result = await importYouTubePlaylist(ytPlaylistId);
        sendJson(res, 200, result);
        return;
      }

      const spPlaylistId = extractSpotifyPlaylistId(targetUrl);
      if (spPlaylistId) {
        const result = await importSpotifyPlaylist(spPlaylistId, spToken);
        sendJson(res, 200, result);
        return;
      }

      sendJson(res, 400, {
        error: 'Link não reconhecido. Cole uma URL de playlist do YouTube (youtube.com/playlist?list=...) ou do Spotify (open.spotify.com/playlist/...).',
      });
      return;
    }

    if (url.pathname === '/api/import-text-list' && req.method === 'POST') {
      const body = await readJsonBody(req);
      const name = String(body.name || 'Playlist Importada').trim() || 'Playlist Importada';
      const rawLines = Array.isArray(body.lines)
        ? body.lines
        : String(body.text || '').split(/\r?\n/);
      const tracks = await importTracksFromTextList(rawLines);
      sendJson(res, 200, {
        name,
        description: `Importada por lista (${tracks.length} faixas)`,
        source: 'catalog',
        tracks,
      });
      return;
    }

    if (url.pathname === '/api/trending') {
      const tracks = await fetchTrendingStudioTracks();
      sendJson(res, 200, { tracks });
      return;
    }

    if (url.pathname === '/api/suggest') {
      const q = (url.searchParams.get('q') || '').trim();
      if (q.length < 2) {
        sendJson(res, 200, { artists: [], tracks: [] });
        return;
      }

      const key = normalizeText(q);
      const cached = suggestCache.get(key);
      if (cached && Date.now() < cached.expiresAt) {
        sendJson(res, 200, cached.payload);
        return;
      }

      const [artists, tracks] = await Promise.all([
        searchStudioArtists(q, 4).catch(() => []),
        searchStudioCatalog(q, 5).catch(() => []),
      ]);

      const payload = { artists, tracks };
      if (artists.length > 0 || tracks.length > 0) {
        suggestCache.set(key, { payload, expiresAt: Date.now() + CACHE_TTL_MS });
      }
      sendJson(res, 200, payload);
      return;
    }

    if (url.pathname === '/api/featured-artists') {
      const artists = await fetchFeaturedArtists();
      sendJson(res, 200, { artists });
      return;
    }

    if (url.pathname === '/api/artist-by-name') {
      const name = (url.searchParams.get('name') || '').trim();
      if (!name) {
        sendJson(res, 400, { error: 'Nome do artista obrigatório.' });
        return;
      }
      const primaryName = name.split(/[,;&]|\bfeat\.?\b|\bft\.?\b|\bpart\.?\b/i)[0].trim() || name;
      const matches = await searchStudioArtists(primaryName, 3);
      if (matches.length === 0) {
        sendJson(res, 404, { error: `Artista "${name}" não encontrado.` });
        return;
      }
      const data = await fetchArtistTopTracks(matches[0].id, 15);
      sendJson(res, 200, data);
      return;
    }

    if (url.pathname.startsWith('/api/artist/')) {
      const artistId = url.pathname.replace('/api/artist/', '').trim();
      if (!artistId) {
        sendJson(res, 400, { error: 'Artist ID obrigatório.' });
        return;
      }
      const data = await fetchArtistTopTracks(artistId, 15);
      sendJson(res, 200, data);
      return;
    }

    if (url.pathname === '/api/radio') {
      const artist = (url.searchParams.get('artist') || '').trim();
      const title = (url.searchParams.get('title') || '').trim();
      const exclude = (url.searchParams.get('exclude') || '').split(',');
      const tracks = await fetchRadioTracks(artist, title, exclude);
      sendJson(res, 200, { tracks });
      return;
    }

    if (url.pathname === '/api/search') {
      const q = (url.searchParams.get('q') || '').trim();
      const source = (url.searchParams.get('source') || 'all').toLowerCase();
      if (!q) {
        sendJson(res, 200, {
          artists: [],
          topArtist: null,
          topArtistTracks: [],
          tracks: [],
          errors: [],
        });
        return;
      }

      const cacheKey = `${source}::${normalizeText(q)}`;
      const cached = searchCache.get(cacheKey);
      if (cached && Date.now() < cached.expiresAt) {
        sendJson(res, 200, cached.payload);
        return;
      }

      const tracks = [];
      const errors = [];
      let artists = [];
      let topArtist = null;
      let topArtistTracks = [];
      const tasks = [];

      tasks.push(
        (async () => {
          artists = await searchStudioArtists(q, 6);
          if (artists.length > 0) {
            topArtist = artists[0];
            const topData = await fetchArtistTopTracks(topArtist.id, 8);
            if (topData.artist) topArtist = topData.artist;
            topArtistTracks = topData.topTracks || [];
          }
        })().catch(() => {}),
      );

      if (source === 'all' || source === 'spotify' || source === 'catalog') {
        tasks.push(
          (async () => {
            if (source === 'all' || source === 'spotify') {
              const sp = await searchSpotify(q, 8);
              if (sp.length > 0) {
                tracks.push(...sp);
                if (source === 'spotify') return;
              }
            }
            const cat = await searchStudioCatalog(q, source === 'catalog' ? 15 : 8);
            tracks.push(...cat);
          })().catch((err) => errors.push(err.message)),
        );
      }

      if (source === 'all' || source === 'youtube') {
        tasks.push(
          searchYouTube(q, source === 'youtube' ? 12 : 8)
            .then((list) => tracks.push(...list))
            .catch((err) => errors.push(err.message)),
        );
      }

      await Promise.all(tasks);

      let finalTracks = tracks;
      if (source === 'all') {
        const studio = tracks.filter(
          (t) => t.source === 'spotify' || t.source === 'catalog',
        );
        const yt = tracks.filter((t) => t.source === 'youtube');
        const merged = [];
        const maxLen = Math.max(studio.length, yt.length);
        for (let i = 0; i < maxLen; i++) {
          if (i < studio.length) merged.push(studio[i]);
          if (i < yt.length) merged.push(yt[i]);
        }
        finalTracks = merged;
      }

      const payload = {
        artists,
        topArtist,
        topArtistTracks,
        tracks: finalTracks,
        errors,
      };
      if (finalTracks.length > 0 || artists.length > 0) {
        searchCache.set(cacheKey, {
          payload,
          expiresAt: Date.now() + CACHE_TTL_MS,
        });
      }
      sendJson(res, 200, payload);
      return;
    }

    if (url.pathname === '/api/resolve-youtube') {
      const title = (url.searchParams.get('title') || '').trim();
      const artist = (url.searchParams.get('artist') || '').trim();
      const album = (url.searchParams.get('album') || '').trim();
      const durationMs = Number(url.searchParams.get('durationMs') || 0);
      if (!title) {
        sendJson(res, 400, { error: 'Parâmetro title obrigatório.' });
        return;
      }
      const candidates = await resolveYouTubeCandidates(title, artist, album, durationMs);
      if (candidates.length === 0) {
        sendJson(res, 404, { error: 'Nenhum vídeo correspondente encontrado.' });
        return;
      }
      const videoId = candidates[0];
      sendJson(res, 200, {
        videoId,
        candidates,
        embedUrl: `/embed/youtube/${videoId}`,
        watchUrl: `https://www.youtube.com/watch?v=${videoId}`,
      });
      return;
    }

    if (url.pathname.startsWith('/embed/youtube/')) {
      const videoId = url.pathname.replace('/embed/youtube/', '').trim();
      const extra = (url.searchParams.get('candidates') || '')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean);
      const gen = Number(url.searchParams.get('gen') || 1);
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Referrer-Policy': 'strict-origin-when-cross-origin',
      });
      res.end(renderYouTubeEmbedHtml(videoId, extra, gen));
      return;
    }

    sendJson(res, 404, { error: 'Rota não encontrada.' });
  } catch (err) {
    sendJson(res, 500, { error: err.message || 'Erro interno no servidor.' });
  }
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`Zynk Music Backend rodando em http://127.0.0.1:${PORT}`);
});
