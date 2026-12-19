import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { createMp3DownloadHandler } from './mp3-download.mjs';
import { createAdminStatsModule } from './admin-stats.mjs';
import { createNotificationsModule } from './notifications.mjs';

const handleMp3Download = createMp3DownloadHandler();

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const CACHE_FILE = path.join(__dirname, 'cache.json');
const SOCIAL_FILE = path.join(__dirname, 'social.json');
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
const ADMIN_STATS_KEY = (process.env.ADMIN_STATS_KEY || '').trim();
function compareSemverStr(a, b) {
  const pa = String(a || '0').replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = String(b || '0').replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < 3; i++) {
    if ((pa[i] || 0) !== (pb[i] || 0)) return (pa[i] || 0) - (pb[i] || 0);
  }
  return 0;
}

const CODE_LATEST_VERSION = '1.4.2';
const CODE_LATEST_BUILD = 11;
const ENV_LATEST_VERSION = (process.env.APP_LATEST_VERSION || '').trim();
const APP_LATEST_VERSION =
  ENV_LATEST_VERSION && compareSemverStr(ENV_LATEST_VERSION, CODE_LATEST_VERSION) > 0
    ? ENV_LATEST_VERSION
    : CODE_LATEST_VERSION;
const APP_LATEST_BUILD = Math.max(Number(process.env.APP_LATEST_BUILD || 0), CODE_LATEST_BUILD);
const APP_WINDOWS_URL =
  (process.env.APP_WINDOWS_URL || '').trim() ||
  `https://github.com/${(process.env.GITHUB_REPO || 'zFearX/zynk-music').trim()}/releases/download/v${APP_LATEST_VERSION}/ZynkMusic-Setup-v${APP_LATEST_VERSION}.exe`;
const APP_ANDROID_URL =
  (process.env.APP_ANDROID_URL || '').trim() ||
  `https://github.com/${(process.env.GITHUB_REPO || 'zFearX/zynk-music').trim()}/releases/download/v${APP_LATEST_VERSION}/ZynkMusic-Android-v${APP_LATEST_VERSION}.apk`;
const APP_RELEASE_NOTES = (process.env.APP_RELEASE_NOTES || 'Novo ícone oficial, app Android muito mais leve (68,8 MB), central de notificações, foto nas playlists colaborativas, estabilidade na Zynk Jam e melhorias de contraste nos temas.').trim();
const GITHUB_REPO = (process.env.GITHUB_REPO || 'zFearX/zynk-music').trim();
const WEBSITE_DIR = path.join(__dirname, '..', 'website');
const PWA_DIR = path.join(__dirname, '..', 'pwa');
const PWA_BUILD_REV = '15'; // Bump to trigger Render deploy when only pwa/website changes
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
const closedJamCodes = new Map(); // code -> closedAtMs (distinguishes explicit /leave from server restart)
const googleAuthSessions = new Map();
const blockedVideoIds = new Set();
let ytSearchApiExhaustedUntil = 0;
let trendingCache = null;
const CACHE_TTL_MS = 1000 * 60 * 30; // 30 minutes

// --- LIVE FRIEND ACTIVITY ("OUVINDO AGORA") & COLLABORATIVE PLAYLISTS ---
const friendActivityMap = new Map();
let friendActivityLoaded = false;
const collabPlaylistsMap = new Map();
let collabPlaylistsLoaded = false;

async function ensureFriendActivityLoaded() {
  if (friendActivityLoaded || !SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  friendActivityLoaded = true;
  try {
    const resp = await fetch(
      `${SUPABASE_URL}/rest/v1/zynk_friend_activity?select=*&order=updated_at.desc&limit=200`,
      {
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
        },
      },
    );
    if (resp.ok) {
      const rows = await resp.json();
      if (Array.isArray(rows)) {
        for (const r of rows) {
          if (!r?.user_id) continue;
          friendActivityMap.set(r.user_id, {
            userId: r.user_id,
            displayName: r.display_name || 'Ouvinte',
            photoUrl: r.photo_url || null,
            track: r.track_json || null,
            isPlaying: Boolean(r.is_playing),
            isVisible: r.is_visible !== false,
            updatedAt: r.updated_at || new Date().toISOString(),
          });
        }
      }
    }
  } catch (_) {}
}

async function ensureCollabPlaylistsLoaded() {
  if (collabPlaylistsLoaded || !SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  collabPlaylistsLoaded = true;
  try {
    const resp = await fetch(
      `${SUPABASE_URL}/rest/v1/zynk_collab_playlists?select=*&order=updated_at.desc&limit=300`,
      {
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
        },
      },
    );
    if (resp.ok) {
      const rows = await resp.json();
      if (Array.isArray(rows)) {
        for (const r of rows) {
          if (!r?.code) continue;
          collabPlaylistsMap.set(r.code, {
            code: r.code,
            name: r.name || 'Playlist Colaborativa',
            description: r.description || '',
            ownerId: r.owner_id || '',
            ownerName: r.owner_name || 'Criador',
            coverImageUrl: r.cover_image_url || null,
            memberIds: Array.isArray(r.member_ids) ? r.member_ids : [],
            tracks: Array.isArray(r.tracks_json) ? r.tracks_json : [],
            updatedAt: r.updated_at || new Date().toISOString(),
          });
        }
      }
    }
  } catch (_) {}
}

async function saveCollabPlaylistSupabase(pl) {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  try {
    await fetch(`${SUPABASE_URL}/rest/v1/zynk_collab_playlists`, {
      method: 'POST',
      headers: {
        apikey: SUPABASE_ANON_KEY,
        Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
        'Content-Type': 'application/json',
        Prefer: 'resolution=merge-duplicates',
      },
      body: JSON.stringify({
        code: pl.code,
        name: pl.name,
        description: pl.description || '',
        owner_id: pl.ownerId,
        owner_name: pl.ownerName,
        cover_image_url: pl.coverImageUrl || null,
        member_ids: pl.memberIds || [],
        tracks_json: pl.tracks || [],
        updated_at: pl.updatedAt || new Date().toISOString(),
      }),
    });
  } catch (_) {}
}

function generateCollabCode() {
  const digits = Math.floor(1000 + Math.random() * 9000);
  return `COLLAB-${digits}`;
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

// --- SOCIAL PROFILES & FOLLOW GRAPH (FRIENDS CAN FOLLOW EACH OTHER) ---
const socialUsers = new Map(); // userId -> { id, displayName, photoUrl, publicPlaylists, topArtists, updatedAt }
const socialFollowing = new Map(); // userId -> Set<targetUserId>

function loadSocialStore() {
  try {
    if (!fs.existsSync(SOCIAL_FILE)) return;
    const raw = JSON.parse(fs.readFileSync(SOCIAL_FILE, 'utf8'));
    if (raw && typeof raw.users === 'object') {
      for (const [id, u] of Object.entries(raw.users)) {
        if (u && u.id) socialUsers.set(id, u);
      }
    }
    if (raw && typeof raw.following === 'object') {
      for (const [id, list] of Object.entries(raw.following)) {
        if (Array.isArray(list)) socialFollowing.set(id, new Set(list));
      }
    }
  } catch (_) {}
}

let socialSaveTimer = null;
function scheduleSaveSocialStore() {
  if (socialSaveTimer) return;
  socialSaveTimer = setTimeout(() => {
    socialSaveTimer = null;
    try {
      const obj = {
        users: Object.fromEntries(socialUsers.entries()),
        following: Object.fromEntries(
          [...socialFollowing.entries()].map(([k, set]) => [k, [...set]]),
        ),
      };
      fs.writeFileSync(SOCIAL_FILE, JSON.stringify(obj), 'utf8');
    } catch (_) {}
  }, 1200);
}

function getFollowersOf(targetId) {
  const ids = [];
  for (const [uid, set] of socialFollowing.entries()) {
    if (set.has(targetId)) ids.push(uid);
  }
  return ids;
}

function serializeSocialSummary(u, viewerId = '') {
  const viewerSet = viewerId ? socialFollowing.get(viewerId) : null;
  const followers = getFollowersOf(u.id);
  const following = socialFollowing.get(u.id);
  return {
    id: u.id,
    displayName: u.displayName || 'Ouvinte',
    photoUrl: u.photoUrl || null,
    playlistsCount: Array.isArray(u.publicPlaylists) ? u.publicPlaylists.length : 0,
    followersCount: followers.length,
    followingCount: following ? following.size : 0,
    isFollowing: viewerSet ? viewerSet.has(u.id) : false,
    updatedAt: u.updatedAt || null,
  };
}

loadSocialStore();

async function loadSocialFromSupabase() {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  try {
    const headers = {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
    };
    const [pResp, fResp] = await Promise.all([
      fetch(`${SUPABASE_URL}/rest/v1/zynk_social_profiles?select=*`, { headers }),
      fetch(`${SUPABASE_URL}/rest/v1/zynk_social_follows?select=*`, { headers }),
    ]);
    if (pResp.ok) {
      const rows = await pResp.json();
      if (Array.isArray(rows)) {
        for (const r of rows) {
          if (!r?.user_id) continue;
          socialUsers.set(r.user_id, {
            id: r.user_id,
            displayName: r.display_name || 'Ouvinte',
            photoUrl: r.photo_url || null,
            publicPlaylists: Array.isArray(r.public_playlists_json)
              ? r.public_playlists_json
              : [],
            topArtists: Array.isArray(r.top_artists_json)
              ? r.top_artists_json
              : [],
            updatedAt: r.updated_at || null,
          });
        }
      }
    }
    if (fResp.ok) {
      const rows = await fResp.json();
      if (Array.isArray(rows)) {
        for (const r of rows) {
          if (!r?.follower_id || !r?.target_id) continue;
          if (!socialFollowing.has(r.follower_id)) {
            socialFollowing.set(r.follower_id, new Set());
          }
          socialFollowing.get(r.follower_id).add(r.target_id);
        }
      }
    }
  } catch (_) {}
}

async function upsertSocialProfileSupabase(record) {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  try {
    await fetch(
      `${SUPABASE_URL}/rest/v1/zynk_social_profiles?on_conflict=user_id`,
      {
        method: 'POST',
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
          'Content-Type': 'application/json',
          Prefer: 'resolution=merge-duplicates',
        },
        body: JSON.stringify({
          user_id: record.id,
          display_name: record.displayName,
          photo_url: record.photoUrl,
          public_playlists_json: record.publicPlaylists || [],
          top_artists_json: record.topArtists || [],
          updated_at: record.updatedAt || new Date().toISOString(),
        }),
      },
    );
  } catch (_) {}
}

async function syncSocialFollowSupabase(followerId, targetId, isFollowing) {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  try {
    const headers = {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      'Content-Type': 'application/json',
    };
    if (isFollowing) {
      await fetch(
        `${SUPABASE_URL}/rest/v1/zynk_social_follows?on_conflict=follower_id,target_id`,
        {
          method: 'POST',
          headers: { ...headers, Prefer: 'resolution=merge-duplicates' },
          body: JSON.stringify({
            follower_id: followerId,
            target_id: targetId,
          }),
        },
      );
    } else {
      const delUrl = new URL(`${SUPABASE_URL}/rest/v1/zynk_social_follows`);
      delUrl.searchParams.set('follower_id', `eq.${followerId}`);
      delUrl.searchParams.set('target_id', `eq.${targetId}`);
      await fetch(delUrl, { method: 'DELETE', headers });
    }
  } catch (_) {}
}

let socialSupabaseLoaded = false;
let socialSupabaseLoadPromise = null;

async function ensureSocialLoaded() {
  if (socialSupabaseLoaded || !SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  if (!socialSupabaseLoadPromise) {
    socialSupabaseLoadPromise = loadSocialFromSupabase()
      .then(() => {
        socialSupabaseLoaded = true;
      })
      .catch(() => {})
      .finally(() => {
        socialSupabaseLoadPromise = null;
      });
  }
  await socialSupabaseLoadPromise;
}

ensureSocialLoaded();

// --- INDEPENDENT CREATORS MUSIC PLATFORM (SUPABASE TABLE + STORAGE) ---
const creatorTracks = new Map(); // trackId -> { id, creatorId, creatorName, creatorPhotoUrl, title, genre, source, sourceUri, artworkUrl, durationMs, createdAt }
let creatorsLoaded = false;
let creatorsLoadPromise = null;

function extractYouTubeVideoIdFromUrl(raw = '') {
  const s = String(raw || '').trim();
  if (/^[a-zA-Z0-9_-]{11}$/.test(s)) return s;
  try {
    const u = new URL(s);
    if (u.hostname.includes('youtu.be')) {
      const id = u.pathname.replace(/^\/+/, '').split('/')[0];
      if (id && id.length >= 10) return id;
    }
    const v = u.searchParams.get('v');
    if (v && v.length >= 10) return v;
    const m = u.pathname.match(/\/(?:shorts|embed)\/([a-zA-Z0-9_-]{10,})/);
    if (m) return m[1];
  } catch (_) {}
  return null;
}

function mapCreatorTrackToZynkTrack(row) {
  return {
    id: row.id,
    title: row.title,
    artist: row.creatorName,
    album: `Criador Zynk • ${row.genre || 'Independente'}`,
    durationMs: Number(row.durationMs || 180000),
    source: row.source || 'catalog',
    sourceUri: row.sourceUri,
    artworkUrl: row.artworkUrl || row.creatorPhotoUrl || null,
    accentColorValue: 0xFF22D3EE,
    creatorId: row.creatorId,
    genre: row.genre || 'Independente',
    hasLyrics: Boolean(row.lyrics && String(row.lyrics).trim()),
    createdAt: row.createdAt || null,
  };
}

async function ensureCreatorsLoaded() {
  if (creatorsLoaded || !SUPABASE_URL || !SUPABASE_ANON_KEY) return;
  if (!creatorsLoadPromise) {
    creatorsLoadPromise = (async () => {
      try {
        const resp = await fetch(
          `${SUPABASE_URL}/rest/v1/zynk_creator_tracks?select=*&order=created_at.desc&limit=500`,
          {
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
            },
          },
        );
        if (resp.ok) {
          const rows = await resp.json();
          if (Array.isArray(rows)) {
            for (const r of rows) {
              if (!r?.id) continue;
              creatorTracks.set(r.id, {
                id: r.id,
                creatorId: r.creator_id,
                creatorName: r.creator_name,
                creatorPhotoUrl: r.creator_photo_url || null,
                title: r.title,
                genre: r.genre || 'Independente',
                source: r.source || 'catalog',
                sourceUri: r.source_uri,
                artworkUrl: r.artwork_url || null,
                lyrics: r.lyrics || null,
                durationMs: Number(r.duration_ms || 180000),
                createdAt: r.created_at || null,
              });
            }
          }
        }
        creatorsLoaded = true;
      } catch (_) {}
    })().finally(() => {
      creatorsLoadPromise = null;
    });
  }
  await creatorsLoadPromise;
}

ensureCreatorsLoaded();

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

  const matchWord = (paddedText, word) =>
    word.length <= 4
      ? paddedText.includes(` ${word} `)
      : paddedText.includes(word);

  const filterTitleMatched = (list) =>
    list.filter((t) => {
      const vTitle = normalizeText(t.title);
      if (!vTitle) return false;
      const paddedV = ` ${vTitle} `;
      if (normCleanTitle) {
        if (normCleanTitle.length <= 6) {
          if (paddedV.includes(` ${normCleanTitle} `)) return true;
        } else if (vTitle.includes(normCleanTitle)) {
          return true;
        }
      }
      if (normTitle) {
        if (normTitle.length <= 6) {
          if (paddedV.includes(` ${normTitle} `)) return true;
        } else if (vTitle.includes(normTitle)) {
          return true;
        }
      }
      if (titleWords.length === 0) return false;
      const allMatched = titleWords.filter((w) => matchWord(paddedV, w)).length;
      if (distinctiveTitleWords.length > 0) {
        const distMatched = distinctiveTitleWords.filter((w) =>
          matchWord(paddedV, w),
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
    'slowed down',
    'reverb',
    'reverbed',
    'pitched',
    'daycore',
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
    'mtg',
    'mtgv',
    'phonk',
    'bossa nova',
    'acustico',
    'acustica',
    'acoustic',
    'versao funk',
    'versao piseiro',
    'versao arrocha',
    'versao forro',
    'versao pagode',
    'versao rock',
    'reggae version',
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

  const paddedNormArtist = ` ${normArtist} `;
  const reqHasSlashOrPlus = title.includes('/') || title.includes('+');

  const scored = pool.map((t, index) => {
    const vTitle = normalizeText(t.title);
    const vChannel = normalizeText(t.artist);
    let score = 10 - index;

    // Penalize multi-song medleys/pot-pourris ("Música A / Música B" or "A + B")
    // when the user requested a single song!
    if (
      !reqHasSlashOrPlus &&
      /\s[\/+]\s/.test(t.title || '') &&
      durationMs > 30000 &&
      t.durationMs > durationMs + 35000
    ) {
      score -= 45;
    }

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
        !paddedNormTitle.includes(` ${mod} `) &&
        !paddedNormArtist.includes(` ${mod} `)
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
  let offsetMs = 0;
  const offsetRe = /^\[offset:\s*([+-]?\d+)\s*\]$/i;
  const tagRe = /\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]/g;

  for (const rawLine of String(lrc).split(/\r?\n/)) {
    const trimmed = rawLine.trim();
    if (!trimmed) continue;
    const offMatch = offsetRe.exec(trimmed);
    if (offMatch) {
      offsetMs = Number(offMatch[1]) || 0;
      continue;
    }
    const timestamps = [];
    tagRe.lastIndex = 0;
    let m;
    while ((m = tagRe.exec(trimmed)) !== null) {
      const min = Number(m[1]);
      const sec = Number(m[2]);
      const fracRaw = (m[3] || '0').padEnd(3, '0').slice(0, 3);
      timestamps.push(min * 60000 + sec * 1000 + Number(fracRaw));
    }
    if (timestamps.length === 0) continue;
    const text = trimmed.replace(tagRe, '').trim();
    if (!text) continue;
    for (const ts of timestamps) {
      lines.push({ timeMs: Math.max(0, ts + offsetMs), text });
    }
  }
  lines.sort((a, b) => a.timeMs - b.timeMs);
  return lines;
}

function detectVersionKind(raw = '') {
  const s = normalizeText(raw);
  if (/\b(ao vivo|live|acustico ao vivo)\b/.test(s)) return 'live';
  if (/\b(acustico|acoustic|unplugged)\b/.test(s)) return 'acoustic';
  if (/\b(remix|funk remix|electro|mashup)\b/.test(s)) return 'remix';
  if (/\b(sped up|speed up|nightcore)\b/.test(s)) return 'spedup';
  if (/\b(slowed|reverb)\b/.test(s)) return 'slowed';
  return 'studio';
}

async function fetchSyncedLyrics(title, artist, album = '', durationSec = 0) {
  const requestedKind = detectVersionKind(`${title} ${album}`);

  // Clean search/YouTube title & artist noise so tracks played from Buscar match reliably
  const cleanArtist = String(artist || '')
    .replace(/\s*-\s*topic\b/gi, '')
    .replace(/\b(vevo|oficial|official|music|channel)\b/gi, '')
    .replace(/\s+/g, ' ')
    .trim();
  const primaryArtist = cleanArtist.split(/[,;&]|\bfeat\.?\b|\bft\.?\b|\bpart\.?\b/i)[0].trim() || cleanArtist;

  let cleanTitle = String(title || '')
    .replace(/\s*\([^)]*\)\s*/g, ' ')
    .replace(/\s*\[[^\]]*\]\s*/g, ' ')
    .replace(/\b(feat\.?|ft\.?|part\.?)\s+[^-|/]+/gi, ' ')
    .replace(/\s*[-|]\s*(ao vivo|clipe oficial|official video|official audio|lyric video|lyrics|letra|áudio oficial|audio oficial|remaster.*).*$/gi, '')
    .replace(/\s+/g, ' ')
    .trim();

  // Strip "Artist - Title" prefix if present (common on YouTube search results)
  if (primaryArtist && cleanTitle.toLowerCase().startsWith(`${primaryArtist.toLowerCase()} - `)) {
    cleanTitle = cleanTitle.slice(primaryArtist.length + 3).trim();
  }
  const effectiveTitle = cleanTitle || title;
  const effectiveArtist = cleanArtist || artist;
  const durBucket = durationSec > 20 ? Math.round(durationSec / 5) * 5 : 0;

  const cacheKey = `${normalizeText(effectiveArtist)}::${normalizeText(effectiveTitle)}::${requestedKind}::${durBucket}`;
  const cached = lyricsCache.get(cacheKey);
  if (cached && Date.now() < cached.expiresAt) {
    return cached.payload;
  }

  let data = null;

  // 1. Exact match via LRCLIB /api/get (only accept if synced AND duration matches closely)
  try {
    const getUrl = new URL('https://lrclib.net/api/get');
    getUrl.searchParams.set('track_name', effectiveTitle);
    getUrl.searchParams.set('artist_name', primaryArtist || effectiveArtist);
    if (album && !['single', 'youtube', 'em alta'].includes(album.toLowerCase())) {
      getUrl.searchParams.set('album_name', album);
    }
    if (durationSec > 20) {
      getUrl.searchParams.set('duration', String(Math.round(durationSec)));
    }
    const resp = await fetch(getUrl, {
      headers: { 'User-Agent': 'ZynkMusic/1.0' },
    });
    if (resp.ok) {
      const candidate = await resp.json();
      const candKind = detectVersionKind(`${candidate?.trackName || ''} ${candidate?.albumName || ''}`);
      const durDiff = (durationSec > 20 && candidate?.duration)
        ? Math.abs(Number(candidate.duration) - durationSec)
        : 0;
      if (candidate && candidate.syncedLyrics && durDiff <= 6 && candKind === requestedKind) {
        data = candidate;
      }
    }
  } catch (_) {}

  // 2. Smart search via LRCLIB /api/search scoring exact duration + version kind
  // so we never pick a Live/Acoustic LRC for a Studio track (or vice versa)!
  if (!data || !data.syncedLyrics) {
    try {
      const normReqTitle = normalizeText(effectiveTitle);
      const normReqArtist = normalizeText(primaryArtist || effectiveArtist);
      const reqTitleTokens = normReqTitle.split(' ').filter((w) => w.length >= 2);
      const reqArtistTokens = normReqArtist.split(' ').filter((w) => w.length >= 3);

      const candidatesMap = new Map();
      const addList = (arr) => {
        if (!Array.isArray(arr)) return;
        for (const item of arr) {
          if (item && item.id != null && (item.syncedLyrics || item.plainLyrics)) {
            candidatesMap.set(item.id, item);
          }
        }
      };

      const searchUrl = new URL('https://lrclib.net/api/search');
      searchUrl.searchParams.set('track_name', effectiveTitle);
      if (primaryArtist) searchUrl.searchParams.set('artist_name', primaryArtist);

      const resp = await fetch(searchUrl, {
        headers: { 'User-Agent': 'ZynkMusic/1.0' },
      });
      if (resp.ok) {
        addList(await resp.json());
      }

      // Also try q= search if few synced candidates found
      const hasCloseSynced = [...candidatesMap.values()].some(
        (c) => c.syncedLyrics && (durationSec <= 20 || !c.duration || Math.abs(Number(c.duration) - durationSec) <= 5),
      );
      if (!hasCloseSynced) {
        const qUrl = new URL('https://lrclib.net/api/search');
        qUrl.searchParams.set('q', `${effectiveTitle} ${primaryArtist}`.trim());
        const qResp = await fetch(qUrl, {
          headers: { 'User-Agent': 'ZynkMusic/1.0' },
        });
        if (qResp.ok) {
          addList(await qResp.json());
        }
      }

      const list = [...candidatesMap.values()];
      const validMatches = list
        .map((item) => {
          const candTitle = normalizeText(
            String(item.trackName || '').replace(/\s*\([^)]*\)\s*/g, ' '),
          );
          const candArtist = normalizeText(String(item.artistName || ''));
          const candKind = detectVersionKind(`${item.trackName || ''} ${item.albumName || ''}`);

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
          if (item.syncedLyrics) score += 20;

          // Match studio vs live/acoustic/remix so timestamps align!
          if (candKind === requestedKind) score += 18;
          else score -= 24;

          // Strong duration matching: closest duration almost always has exact timestamps
          if (durationSec > 20 && item.duration) {
            const diff = Math.abs(Number(item.duration) - durationSec);
            if (diff <= 2) score += 45;
            else if (diff <= 5) score += 32;
            else if (diff <= 10) score += 15;
            else if (diff <= 18) score -= 12;
            else if (diff <= 30) score -= 28;
            else score -= 50;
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
  const now = Date.now();
  const cutoff = now - 1000 * 60 * 60 * 4; // 4 hours of real inactivity
  for (const [code, room] of jamRooms.entries()) {
    if (room.updatedAt < cutoff) {
      jamRooms.delete(code);
    }
  }
  const closedCutoff = now - 1000 * 60 * 30; // keep explicit-close tombstones for 30 min
  for (const [code, closedAt] of closedJamCodes.entries()) {
    if (closedAt < closedCutoff) {
      closedJamCodes.delete(code);
    }
  }
}

// Keep paused/backgrounded listeners & hosts connected for 30 min without
// dropping them when the OS suspends timers while music is paused.
const JAM_MEMBER_TIMEOUT_MS = 1000 * 60 * 30;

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
  // (skip promotion briefly while recovering a room after server restart so original host reclaims it)
  const isRecovering = room.recoveringUntilMs && now < room.recoveringUntilMs;
  if (!isRecovering && room.memberMap.size > 0 && !room.memberMap.has(room.hostId)) {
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

const adminStats = createAdminStatsModule({
  adminKey: ADMIN_STATS_KEY,
  supabaseUrl: SUPABASE_URL,
  supabaseAnonKey: SUPABASE_ANON_KEY,
  githubRepo: GITHUB_REPO,
  ensureDataLoaded: async () => {
    await Promise.all([
      ensureSocialLoaded(),
      ensureFriendActivityLoaded(),
      ensureCreatorsLoaded(),
      ensureCollabPlaylistsLoaded(),
    ]);
  },
  lookupUserDisplayName: (uid) => {
    const u = socialUsers.get(uid);
    return u?.displayName || null;
  },
  getActiveJams: () =>
    [...jamRooms.values()].map((r) => ({
      code: r.code,
      hostName: r.hostName,
      membersCount: r.memberMap.size,
      trackTitle: r.currentTrack?.title || null,
      trackArtist: r.currentTrack?.artist || null,
      isPlaying: Boolean(r.isPlaying),
    })),
  getListeningNow: () =>
    [...friendActivityMap.values()]
      .sort((a, b) => String(b.updatedAt || '').localeCompare(String(a.updatedAt || '')))
      .slice(0, 15)
      .map((a) => ({
        displayName: a.displayName,
        trackTitle: a.track?.title || null,
        trackArtist: a.track?.artist || null,
        isPlaying: Boolean(a.isPlaying),
        updatedAt: a.updatedAt,
      })),
  getSocialCount: () => socialUsers.size,
  getCreatorTracksCount: () => creatorTracks.size,
  getCollabPlaylistsCount: () => collabPlaylistsMap.size,
  readJsonBody,
  sendJson,
});

const notificationsMod = createNotificationsModule({
  supabaseUrl: SUPABASE_URL,
  supabaseAnonKey: SUPABASE_ANON_KEY,
  readJsonBody,
  sendJson,
});

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    });
    res.end();
    return;
  }

  const url = new URL(req.url || '/', `http://127.0.0.1:${PORT}`);
  if (await adminStats.handleRequest(req, res, url)) return;
  adminStats.trackPassiveRequest(req, url);
  if (await notificationsMod.handleRequest(req, res, url)) return;
  if (await handleMp3Download(req, res, url)) return;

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

    if ((url.pathname === '/app' || url.pathname === '/app/') && req.method === 'GET') {
      const pwaHtml = path.join(PWA_DIR, 'index.html');
      if (fs.existsSync(pwaHtml)) {
        res.writeHead(200, {
          'Content-Type': 'text/html; charset=utf-8',
          'Cache-Control': 'no-cache',
        });
        res.end(fs.readFileSync(pwaHtml));
        return;
      }
    }

    if (url.pathname === '/app/styles.css' && req.method === 'GET') {
      const pwaCss = path.join(PWA_DIR, 'styles.css');
      if (fs.existsSync(pwaCss)) {
        res.writeHead(200, {
          'Content-Type': 'text/css; charset=utf-8',
          'Cache-Control': 'no-cache',
        });
        res.end(fs.readFileSync(pwaCss));
        return;
      }
    }

    if (url.pathname === '/app/app.js' && req.method === 'GET') {
      const pwaJs = path.join(PWA_DIR, 'app.js');
      if (fs.existsSync(pwaJs)) {
        res.writeHead(200, {
          'Content-Type': 'application/javascript; charset=utf-8',
          'Cache-Control': 'no-cache',
        });
        res.end(fs.readFileSync(pwaJs));
        return;
      }
    }

    if (url.pathname === '/app/manifest.webmanifest' && req.method === 'GET') {
      const pwaManifest = path.join(PWA_DIR, 'manifest.webmanifest');
      if (fs.existsSync(pwaManifest)) {
        res.writeHead(200, {
          'Content-Type': 'application/manifest+json; charset=utf-8',
          'Cache-Control': 'no-cache',
        });
        res.end(fs.readFileSync(pwaManifest));
        return;
      }
    }

    if (url.pathname === '/app/sw.js' && req.method === 'GET') {
      const pwaSw = path.join(PWA_DIR, 'sw.js');
      if (fs.existsSync(pwaSw)) {
        res.writeHead(200, {
          'Content-Type': 'application/javascript; charset=utf-8',
          'Service-Worker-Allowed': '/app',
          'Cache-Control': 'no-cache',
        });
        res.end(fs.readFileSync(pwaSw));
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
        releasePageUrl: `https://github.com/${GITHUB_REPO}/releases/tag/v${APP_LATEST_VERSION}`,
        releaseNotes: APP_RELEASE_NOTES,
        publishedAt: null,
      };
      let fetchedFromGithub = false;

      if (GITHUB_REPO) {
        try {
          const ghToken = (process.env.GITHUB_TOKEN || '').trim();
          const ghResp = await fetch(
            `https://api.github.com/repos/${GITHUB_REPO}/releases/latest`,
            {
              headers: {
                Accept: 'application/vnd.github+json',
                'User-Agent': 'ZynkMusic-Updater/1.0',
                ...(ghToken ? { Authorization: `Bearer ${ghToken}` } : {}),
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

            // Only accept GitHub response if it is >= our known latest version
            if (compareSemverStr(cleanVer, APP_LATEST_VERSION) >= 0) {
              const directWinFallback = `https://github.com/${GITHUB_REPO}/releases/download/v${cleanVer}/ZynkMusic-Setup-v${cleanVer}.exe`;
              const directApkFallback = `https://github.com/${GITHUB_REPO}/releases/download/v${cleanVer}/ZynkMusic-Android-v${cleanVer}.apk`;
              payload = {
                version: cleanVer,
                buildNumber: APP_LATEST_BUILD,
                releaseTitle: String(rel.name || `Zynk Music v${cleanVer}`).trim(),
                windowsDownloadUrl:
                  winSetup?.browser_download_url ||
                  winExe?.browser_download_url ||
                  winZip?.browser_download_url ||
                  directWinFallback,
                androidDownloadUrl:
                  apkAsset?.browser_download_url ||
                  directApkFallback,
                releasePageUrl: rel.html_url || `https://github.com/${GITHUB_REPO}/releases/tag/v${cleanVer}`,
                releaseNotes: String(rel.body || '').trim() || APP_RELEASE_NOTES,
                publishedAt: rel.published_at || null,
              };
              fetchedFromGithub = true;
            }
          }
        } catch (_) {}
      }

      if (fetchedFromGithub) {
        githubReleaseCache = {
          payload,
          expiresAt: now + 1000 * 60 * 15, // 15 min cache on valid GitHub response
        };
      } else if (githubReleaseCache?.payload) {
        // Keep last valid GitHub payload if GitHub API rate-limited temporarily
        payload = githubReleaseCache.payload;
        githubReleaseCache.expiresAt = now + 1000 * 60 * 5;
      }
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

      let startBody = {};
      try {
        startBody = await readJsonBody(req);
      } catch (_) {}
      const webRedirect = startBody && startBody.mode === 'web' ? '/app' : null;

      const state = crypto.randomBytes(24).toString('hex');
      const baseUrl = getPublicBaseUrl(req);
      const redirectUri = `${baseUrl}/api/auth/google/callback`;

      googleAuthSessions.set(state, {
        status: 'pending',
        redirectUri,
        webRedirect,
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
        if (session.webRedirect) {
          res.writeHead(302, {
            Location: `${session.webRedirect}?authError=${encodeURIComponent(session.error)}`,
          });
          res.end();
          return;
        }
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

        if (session.webRedirect) {
          res.writeHead(302, {
            Location: `${session.webRedirect}?authState=${encodeURIComponent(state)}`,
          });
          res.end();
          return;
        }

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

    // --- SOCIAL PROFILES, FOLLOWERS & FRIEND DISCOVERY ---
    if (url.pathname === '/api/social/register' && req.method === 'POST') {
      await ensureSocialLoaded();
      const body = await readJsonBody(req);
      const id = String(body.id || '').trim();
      if (!id) {
        sendJson(res, 400, { error: 'id obrigatório.' });
        return;
      }
      const existing = socialUsers.get(id) || { id };
      const displayName =
        String(body.displayName || existing.displayName || 'Ouvinte').trim() ||
        'Ouvinte';
      const photoUrl =
        body.photoUrl !== undefined
          ? (body.photoUrl ? String(body.photoUrl).trim() : null)
          : (existing.photoUrl || null);
      const publicPlaylists = Array.isArray(body.publicPlaylists)
        ? body.publicPlaylists.slice(0, 30)
        : (existing.publicPlaylists || []);
      const topArtists = Array.isArray(body.topArtists)
        ? body.topArtists.slice(0, 12)
        : (existing.topArtists || []);

      const record = {
        id,
        displayName,
        photoUrl,
        publicPlaylists,
        topArtists,
        updatedAt: new Date().toISOString(),
      };
      socialUsers.set(id, record);
      scheduleSaveSocialStore();
      await upsertSocialProfileSupabase(record);
      sendJson(res, 200, { ok: true, profile: serializeSocialSummary(record, id) });
      return;
    }

    if (url.pathname === '/api/social/search' && req.method === 'GET') {
      await ensureSocialLoaded();
      const q = normalizeText(url.searchParams.get('q') || '');
      const viewerId = (url.searchParams.get('viewerId') || '').trim();

      // Only return friends when the user explicitly searches by full or
      // near-complete name (never dump all users on empty query!).
      if (q.length < 3) {
        sendJson(res, 200, { users: [] });
        return;
      }

      const all = [...socialUsers.values()].filter((u) => u.id !== viewerId);
      const matched = all.filter((u) => {
        const name = normalizeText(u.displayName || '');
        if (!name) return false;
        if (name === q) return true;
        if (
          name.startsWith(q) &&
          q.length >= Math.max(3, Math.ceil(name.length * 0.6))
        ) {
          return true;
        }
        const words = name.split(' ').filter((w) => w.length >= 3);
        if (words.some((w) => w === q)) return true;
        if (
          name.includes(q) &&
          q.length >= Math.max(4, Math.ceil(name.length * 0.65))
        ) {
          return true;
        }
        return false;
      });
      matched.sort((a, b) => {
        const aExact = normalizeText(a.displayName || '') === q ? 1 : 0;
        const bExact = normalizeText(b.displayName || '') === q ? 1 : 0;
        if (aExact !== bExact) return bExact - aExact;
        return String(b.updatedAt || '').localeCompare(String(a.updatedAt || ''));
      });
      sendJson(res, 200, {
        users: matched.slice(0, 20).map((u) => serializeSocialSummary(u, viewerId)),
      });
      return;
    }

    if (url.pathname.startsWith('/api/social/profile/') && req.method === 'GET') {
      await ensureSocialLoaded();
      const targetId = decodeURIComponent(
        url.pathname.replace('/api/social/profile/', '').trim(),
      );
      const viewerId = (url.searchParams.get('viewerId') || '').trim();
      const target = socialUsers.get(targetId) || {
        id: targetId,
        displayName: 'Ouvinte Zynk',
        photoUrl: null,
        publicPlaylists: [],
        topArtists: [],
      };
      const followerIds = getFollowersOf(targetId);
      const followingIds = [...(socialFollowing.get(targetId) || new Set())];

      const followers = followerIds.map((fid) => {
        const u = socialUsers.get(fid) || {
          id: fid,
          displayName: 'Ouvinte Zynk',
          photoUrl: null,
          publicPlaylists: [],
        };
        return serializeSocialSummary(u, viewerId);
      });
      const following = followingIds.map((fid) => {
        const u = socialUsers.get(fid) || {
          id: fid,
          displayName: 'Ouvinte Zynk',
          photoUrl: null,
          publicPlaylists: [],
        };
        return serializeSocialSummary(u, viewerId);
      });

      sendJson(res, 200, {
        ...serializeSocialSummary(target, viewerId),
        publicPlaylists: target.publicPlaylists || [],
        topArtists: target.topArtists || [],
        followers,
        following,
      });
      return;
    }

    if (url.pathname === '/api/social/follow' && req.method === 'POST') {
      await ensureSocialLoaded();
      const body = await readJsonBody(req);
      const followerId = String(body.followerId || '').trim();
      const targetId = String(body.targetId || '').trim();
      if (!followerId || !targetId || followerId === targetId) {
        sendJson(res, 400, { error: 'IDs inválidos para seguir.' });
        return;
      }
      if (!socialFollowing.has(followerId)) {
        socialFollowing.set(followerId, new Set());
      }
      const set = socialFollowing.get(followerId);
      const wasFollowing = set.has(targetId);
      const shouldFollow =
        body.follow !== undefined ? Boolean(body.follow) : !wasFollowing;
      if (shouldFollow) {
        set.add(targetId);
      } else {
        set.delete(targetId);
      }
      scheduleSaveSocialStore();
      await syncSocialFollowSupabase(followerId, targetId, set.has(targetId));

      if (shouldFollow && !wasFollowing) {
        const actor = socialUsers.get(followerId);
        const actorName = actor?.displayName || String(body.followerName || 'Alguém').trim() || 'Alguém';
        const targetFollowsBack = Boolean(socialFollowing.get(targetId)?.has(followerId));
        notificationsMod
          .createNotification({
            recipientId: targetId,
            type: targetFollowsBack ? 'follow_back' : 'follow',
            actorId: followerId,
            actorName,
            actorPhotoUrl: actor?.photoUrl || null,
            title: targetFollowsBack ? 'Seguiu você de volta' : 'Novo seguidor',
            body: targetFollowsBack
              ? `${actorName} seguiu você de volta.`
              : `${actorName} começou a seguir você.`,
            targetRoute: `/user/${followerId}`,
          })
          .catch(() => {});
      }

      const target = socialUsers.get(targetId) || { id: targetId };
      sendJson(res, 200, {
        ok: true,
        isFollowing: set.has(targetId),
        followersCount: getFollowersOf(targetId).length,
        followingCount: (socialFollowing.get(targetId) || new Set()).size,
        target: serializeSocialSummary(target, followerId),
      });
      return;
    }

    // --- LIVE FRIEND ACTIVITY ("OUVINDO AGORA") ---
    if (url.pathname === '/api/social/now-playing' && req.method === 'POST') {
      await ensureFriendActivityLoaded();
      const body = await readJsonBody(req);
      const userId = String(body.userId || '').trim();
      if (!userId) {
        sendJson(res, 400, { error: 'userId obrigatório.' });
        return;
      }
      const displayName = String(body.displayName || 'Ouvinte').trim() || 'Ouvinte';
      const photoUrl = body.photoUrl ? String(body.photoUrl).trim() : null;
      const isVisible = body.isVisible !== false;
      const isPlaying = Boolean(body.isPlaying);
      const track = isVisible && body.track && typeof body.track === 'object' ? body.track : null;
      const updatedAt = new Date().toISOString();

      const record = { userId, displayName, photoUrl, track, isPlaying, isVisible, updatedAt };
      friendActivityMap.set(userId, record);

      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        fetch(`${SUPABASE_URL}/rest/v1/zynk_friend_activity`, {
          method: 'POST',
          headers: {
            apikey: SUPABASE_ANON_KEY,
            Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
            'Content-Type': 'application/json',
            Prefer: 'resolution=merge-duplicates',
          },
          body: JSON.stringify({
            user_id: userId,
            display_name: displayName,
            photo_url: photoUrl,
            track_json: track,
            is_playing: isPlaying,
            is_visible: isVisible,
            updated_at: updatedAt,
          }),
        }).catch(() => {});
      }
      sendJson(res, 200, { ok: true });
      return;
    }

    if (url.pathname === '/api/social/friends-activity' && req.method === 'GET') {
      await Promise.all([ensureSocialLoaded(), ensureFriendActivityLoaded()]);
      const viewerId = (url.searchParams.get('viewerId') || '').trim();
      const followingSet = viewerId ? (socialFollowing.get(viewerId) || new Set()) : new Set();
      const cutoff = Date.now() - 1000 * 60 * 30; // last 30 minutes
      const items = [];
      for (const act of friendActivityMap.values()) {
        if (!act.isVisible || !act.track) continue;
        if (viewerId && act.userId === viewerId) continue;
        if (viewerId && !followingSet.has(act.userId)) continue;
        const ts = Date.parse(act.updatedAt || '');
        if (!Number.isNaN(ts) && ts < cutoff) continue;
        items.push(act);
      }
      items.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
      sendJson(res, 200, { activities: items.slice(0, 25) });
      return;
    }

    // --- COLLABORATIVE PLAYLISTS (SHARED WITH FRIENDS VIA CODE) ---
    if (url.pathname === '/api/collab-playlists' && req.method === 'GET') {
      await ensureCollabPlaylistsLoaded();
      const userId = (url.searchParams.get('userId') || '').trim();
      let list = [...collabPlaylistsMap.values()];
      if (userId) {
        list = list.filter(
          (pl) => pl.ownerId === userId || (Array.isArray(pl.memberIds) && pl.memberIds.includes(userId)),
        );
      }
      list.sort((a, b) => String(b.updatedAt || '').localeCompare(String(a.updatedAt || '')));
      sendJson(res, 200, { playlists: list });
      return;
    }

    if (url.pathname === '/api/collab-playlists/create' && req.method === 'POST') {
      await ensureCollabPlaylistsLoaded();
      const body = await readJsonBody(req);
      const ownerId = String(body.ownerId || '').trim();
      const ownerName = String(body.ownerName || 'Criador').trim() || 'Criador';
      const name = String(body.name || '').trim();
      const description = String(body.description || '').trim();
      const tracks = Array.isArray(body.tracks) ? body.tracks.slice(0, 300) : [];
      if (!ownerId || !name) {
        sendJson(res, 400, { error: 'Informe o nome da playlist colaborativa.' });
        return;
      }
      let code = generateCollabCode();
      while (collabPlaylistsMap.has(code)) code = generateCollabCode();

      let coverImageUrl = body.coverImageUrl ? String(body.coverImageUrl).trim() : null;
      const coverBase64 = body.coverImageBase64 ? String(body.coverImageBase64).trim() : '';
      if (coverBase64) {
        const cleanB64 = coverBase64.replace(/^data:image\/[a-z0-9.+-]+;base64,/i, '');
        const ext = String(body.coverExt || 'jpg').replace(/[^a-z0-9]/gi, '').toLowerCase() || 'jpg';
        const mime = ext === 'png' ? 'image/png' : ext === 'webp' ? 'image/webp' : 'image/jpeg';
        const buf = Buffer.from(cleanB64, 'base64');
        if (buf.length > 0 && buf.length <= 4 * 1024 * 1024) {
          if (SUPABASE_URL && SUPABASE_ANON_KEY) {
            try {
              const objPath = `collab-covers/${code}_${Date.now()}.${ext}`;
              const up = await fetch(
                `${SUPABASE_URL}/storage/v1/object/zynk-creator-audio/${objPath}`,
                {
                  method: 'POST',
                  headers: {
                    apikey: SUPABASE_ANON_KEY,
                    Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
                    'Content-Type': mime,
                    'x-upsert': 'true',
                  },
                  body: buf,
                },
              );
              if (up.ok) {
                coverImageUrl = `${SUPABASE_URL}/storage/v1/object/public/zynk-creator-audio/${objPath}`;
              }
            } catch (_) {}
          }
          if (!coverImageUrl && buf.length <= 450 * 1024) {
            coverImageUrl = `data:${mime};base64,${cleanB64}`;
          }
        }
      }

      const pl = {
        code,
        name,
        description,
        ownerId,
        ownerName,
        coverImageUrl,
        memberIds: [ownerId],
        tracks,
        updatedAt: new Date().toISOString(),
      };
      collabPlaylistsMap.set(code, pl);
      await saveCollabPlaylistSupabase(pl);
      sendJson(res, 200, { ok: true, playlist: pl });
      return;
    }

    if (url.pathname.startsWith('/api/collab-playlists/')) {
      await ensureCollabPlaylistsLoaded();
      const parts = url.pathname.replace('/api/collab-playlists/', '').split('/').filter(Boolean);
      const code = decodeURIComponent(parts[0] || '').toUpperCase().trim();
      const action = parts[1] || '';
      const pl = collabPlaylistsMap.get(code);
      if (!pl) {
        sendJson(res, 404, { error: `Playlist colaborativa "${code}" não encontrada.` });
        return;
      }

      if (!action && req.method === 'GET') {
        sendJson(res, 200, { playlist: pl });
        return;
      }

      if (action === 'meta' && req.method === 'POST') {
        const body = await readJsonBody(req);
        if (body.name !== undefined) {
          const nextName = String(body.name || '').trim();
          if (nextName) pl.name = nextName;
        }
        if (body.description !== undefined) {
          pl.description = String(body.description || '').trim();
        }
        if (body.clearCover === true) {
          pl.coverImageUrl = null;
        } else if (body.coverImageBase64) {
          const cleanB64 = String(body.coverImageBase64)
            .trim()
            .replace(/^data:image\/[a-z0-9.+-]+;base64,/i, '');
          const ext = String(body.coverExt || 'jpg').replace(/[^a-z0-9]/gi, '').toLowerCase() || 'jpg';
          const mime = ext === 'png' ? 'image/png' : ext === 'webp' ? 'image/webp' : 'image/jpeg';
          const buf = Buffer.from(cleanB64, 'base64');
          if (buf.length > 0 && buf.length <= 4 * 1024 * 1024) {
            let uploadedUrl = null;
            if (SUPABASE_URL && SUPABASE_ANON_KEY) {
              try {
                const objPath = `collab-covers/${code}_${Date.now()}.${ext}`;
                const up = await fetch(
                  `${SUPABASE_URL}/storage/v1/object/zynk-creator-audio/${objPath}`,
                  {
                    method: 'POST',
                    headers: {
                      apikey: SUPABASE_ANON_KEY,
                      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
                      'Content-Type': mime,
                      'x-upsert': 'true',
                    },
                    body: buf,
                  },
                );
                if (up.ok) {
                  uploadedUrl = `${SUPABASE_URL}/storage/v1/object/public/zynk-creator-audio/${objPath}`;
                }
              } catch (_) {}
            }
            if (uploadedUrl) {
              pl.coverImageUrl = uploadedUrl;
            } else if (buf.length <= 450 * 1024) {
              pl.coverImageUrl = `data:${mime};base64,${cleanB64}`;
            }
          }
        } else if (body.coverImageUrl !== undefined) {
          const rawUrl = String(body.coverImageUrl || '').trim();
          pl.coverImageUrl = rawUrl || null;
        }
        pl.updatedAt = new Date().toISOString();
        await saveCollabPlaylistSupabase(pl);
        sendJson(res, 200, { ok: true, playlist: pl });
        return;
      }

      if (action === 'join' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const userId = String(body.userId || '').trim();
        if (!userId) {
          sendJson(res, 400, { error: 'Faça login para entrar em playlists colaborativas.' });
          return;
        }
        if (!pl.memberIds.includes(userId)) {
          pl.memberIds.push(userId);
          pl.updatedAt = new Date().toISOString();
          await saveCollabPlaylistSupabase(pl);
          const actor = socialUsers.get(userId);
          const actorName = actor?.displayName || String(body.userName || 'Um amigo').trim() || 'Um amigo';
          notificationsMod
            .createNotification({
              recipientId: pl.ownerId,
              type: 'collab_join',
              actorId: userId,
              actorName,
              actorPhotoUrl: actor?.photoUrl || null,
              title: 'Playlist colaborativa',
              body: `${actorName} entrou na playlist "${pl.name}".`,
              targetRoute: '/library',
            })
            .catch(() => {});
        }
        sendJson(res, 200, { ok: true, playlist: pl });
        return;
      }

      if (action === 'tracks' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const userId = String(body.userId || '').trim();
        const op = String(body.action || 'add').toLowerCase();
        if (userId && !pl.memberIds.includes(userId)) {
          pl.memberIds.push(userId);
        }
        if (op === 'remove') {
          const trackId = String(body.trackId || '').trim();
          pl.tracks = pl.tracks.filter((t) => String(t.id) !== trackId);
        } else if (body.track && typeof body.track === 'object' && body.track.id) {
          if (!pl.tracks.some((t) => String(t.id) === String(body.track.id))) {
            pl.tracks.push(body.track);
            const actor = userId ? socialUsers.get(userId) : null;
            const actorName = actor?.displayName || String(body.userName || 'Um amigo').trim() || 'Um amigo';
            const recipients = new Set([pl.ownerId, ...pl.memberIds]);
            for (const rid of recipients) {
              if (!rid || rid === userId) continue;
              notificationsMod
                .createNotification({
                  recipientId: rid,
                  type: 'collab_track',
                  actorId: userId || null,
                  actorName,
                  actorPhotoUrl: actor?.photoUrl || null,
                  title: `Nova música em "${pl.name}"`,
                  body: `${actorName} adicionou "${body.track.title || 'uma música'}".`,
                  targetRoute: '/library',
                })
                .catch(() => {});
            }
          }
        }
        pl.updatedAt = new Date().toISOString();
        await saveCollabPlaylistSupabase(pl);
        sendJson(res, 200, { ok: true, playlist: pl });
        return;
      }

      if (!action && req.method === 'DELETE') {
        const userId = (url.searchParams.get('userId') || '').trim();
        if (userId && pl.ownerId !== userId) {
          pl.memberIds = pl.memberIds.filter((id) => id !== userId);
          pl.updatedAt = new Date().toISOString();
          await saveCollabPlaylistSupabase(pl);
          sendJson(res, 200, { ok: true, left: true });
          return;
        }
        collabPlaylistsMap.delete(code);
        if (SUPABASE_URL && SUPABASE_ANON_KEY) {
          try {
            const delUrl = new URL(`${SUPABASE_URL}/rest/v1/zynk_collab_playlists`);
            delUrl.searchParams.set('code', `eq.${code}`);
            await fetch(delUrl, {
              method: 'DELETE',
              headers: {
                apikey: SUPABASE_ANON_KEY,
                Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              },
            });
          } catch (_) {}
        }
        sendJson(res, 200, { ok: true, deleted: true });
        return;
      }
    }

    // --- USER FEEDBACK TO APP CREATOR (SAVED IN SUPABASE) ---
    if (url.pathname === '/api/feedback' && req.method === 'POST') {
      const body = await readJsonBody(req);
      const message = String(body.message || '').trim();
      if (message.length < 3) {
        sendJson(res, 400, { error: 'Escreva uma mensagem com pelo menos 3 caracteres.' });
        return;
      }
      const record = {
        user_id: String(body.userId || '').trim() || null,
        user_name: String(body.userName || 'Anônimo').trim().slice(0, 80) || 'Anônimo',
        category: String(body.category || 'Sugestão').trim().slice(0, 40) || 'Sugestão',
        message: message.slice(0, 2000),
        platform: String(body.platform || 'unknown').trim().slice(0, 30),
        app_version: String(body.appVersion || APP_LATEST_VERSION).trim().slice(0, 24),
      };

      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        try {
          const resp = await fetch(`${SUPABASE_URL}/rest/v1/zynk_feedback`, {
            method: 'POST',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify(record),
          });
          if (!resp.ok) {
            const txt = await resp.text().catch(() => '');
            sendJson(res, 502, { error: `Falha ao salvar feedback: ${txt || resp.status}` });
            return;
          }
        } catch (_) {
          sendJson(res, 502, { error: 'Falha de conexão ao salvar feedback.' });
          return;
        }
      } else {
        try {
          const fbFile = path.join(__dirname, 'feedback.json');
          const arr = fs.existsSync(fbFile)
            ? JSON.parse(fs.readFileSync(fbFile, 'utf8'))
            : [];
          arr.push({ ...record, created_at: new Date().toISOString() });
          fs.writeFileSync(fbFile, JSON.stringify(arr.slice(-500), null, 2), 'utf8');
        } catch (_) {}
      }

      sendJson(res, 200, { ok: true });
      return;
    }

    // --- CREATOR STUDIO: POST / LIST / DELETE ORIGINAL MUSIC ---
    if (url.pathname === '/api/creators/tracks' && req.method === 'GET') {
      await ensureCreatorsLoaded();
      const creatorId = (url.searchParams.get('creatorId') || '').trim();
      const q = normalizeText(url.searchParams.get('q') || '');
      let list = [...creatorTracks.values()];
      if (creatorId) {
        list = list.filter((t) => t.creatorId === creatorId);
      }
      if (q) {
        list = list.filter(
          (t) =>
            normalizeText(t.title).includes(q) ||
            normalizeText(t.creatorName).includes(q) ||
            normalizeText(t.genre).includes(q),
        );
      }
      list.sort((a, b) =>
        String(b.createdAt || '').localeCompare(String(a.createdAt || '')),
      );
      sendJson(res, 200, {
        tracks: list.map(mapCreatorTrackToZynkTrack),
      });
      return;
    }

    if (url.pathname === '/api/creators/tracks' && req.method === 'POST') {
      await ensureCreatorsLoaded();
      const body = await readJsonBody(req);
      const creatorId = String(body.creatorId || '').trim();
      const creatorName = String(body.creatorName || '').trim();
      const title = String(body.title || '').trim();
      const genre = String(body.genre || 'Independente').trim() || 'Independente';
      const creatorPhotoUrl = body.creatorPhotoUrl
        ? String(body.creatorPhotoUrl).trim()
        : null;
      let artworkUrl = body.artworkUrl ? String(body.artworkUrl).trim() : null;
      const artworkBase64 = String(body.artworkBase64 || '').trim();
      const artworkExt = String(body.artworkExt || 'jpg')
        .toLowerCase()
        .replace(/[^a-z0-9]/g, '') || 'jpg';
      const rawLyrics = String(body.lyrics || '').trim();
      const lyrics = rawLyrics ? rawLyrics.slice(0, 25000) : null;
      const durationMs = Math.max(30000, Number(body.durationMs || 180000));

      if (!creatorId || !creatorName || !title) {
        sendJson(res, 400, {
          error: 'Informe o nome do criador e o título da música.',
        });
        return;
      }

      const id = `creator_${crypto.randomBytes(6).toString('hex')}`;
      const safeCreatorId = creatorId.replace(/[^a-zA-Z0-9_-]/g, '_');
      let source = 'catalog';
      let sourceUri = '';

      if (artworkBase64) {
        if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
          sendJson(res, 503, {
            error: 'Configure o Supabase no servidor para enviar capa da música.',
          });
          return;
        }
        const imgBuf = Buffer.from(artworkBase64, 'base64');
        if (imgBuf.length > 4 * 1024 * 1024) {
          sendJson(res, 413, {
            error: 'Foto da capa muito grande. Limite máximo: 4 MB.',
          });
          return;
        }
        const imgMime =
          artworkExt === 'png'
            ? 'image/png'
            : (artworkExt === 'webp' ? 'image/webp' : 'image/jpeg');
        const safeImgExt =
          artworkExt === 'png' || artworkExt === 'webp' ? artworkExt : 'jpg';
        const coverPath = `covers/${safeCreatorId}/${id}.${safeImgExt}`;
        const coverResp = await fetch(
          `${SUPABASE_URL}/storage/v1/object/zynk-creator-audio/${coverPath}`,
          {
            method: 'POST',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              'Content-Type': imgMime,
              'x-upsert': 'true',
            },
            body: imgBuf,
          },
        );
        if (!coverResp.ok) {
          const txt = await coverResp.text().catch(() => '');
          sendJson(res, 502, {
            error: `Falha ao enviar capa pro Storage: ${txt || coverResp.status}`,
          });
          return;
        }
        artworkUrl = `${SUPABASE_URL}/storage/v1/object/public/zynk-creator-audio/${coverPath}`;
      }

      const audioBase64 = String(body.audioBase64 || '').trim();
      const audioExt = String(body.audioExt || 'mp3')
        .toLowerCase()
        .replace(/[^a-z0-9]/g, '') || 'mp3';
      const rawUrl = String(body.audioUrl || '').trim();

      if (audioBase64) {
        if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
          sendJson(res, 503, {
            error: 'Configure o Supabase no servidor para enviar arquivos de áudio.',
          });
          return;
        }
        const buf = Buffer.from(audioBase64, 'base64');
        if (buf.length > 14 * 1024 * 1024) {
          sendJson(res, 413, {
            error: 'Arquivo muito grande. Limite máximo: 14 MB.',
          });
          return;
        }
        const mime =
          audioExt === 'wav'
            ? 'audio/wav'
            : (audioExt === 'm4a' ? 'audio/mp4' : 'audio/mpeg');
        const objectPath = `${creatorId.replace(/[^a-zA-Z0-9_-]/g, '_')}/${id}.${audioExt}`;
        const upResp = await fetch(
          `${SUPABASE_URL}/storage/v1/object/zynk-creator-audio/${objectPath}`,
          {
            method: 'POST',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              'Content-Type': mime,
              'x-upsert': 'true',
            },
            body: buf,
          },
        );
        if (!upResp.ok) {
          const txt = await upResp.text().catch(() => '');
          sendJson(res, 502, {
            error: `Falha ao enviar áudio pro Storage: ${txt || upResp.status}`,
          });
          return;
        }
        source = 'catalog';
        sourceUri = `${SUPABASE_URL}/storage/v1/object/public/zynk-creator-audio/${objectPath}`;
      } else if (rawUrl) {
        const ytId = extractYouTubeVideoIdFromUrl(rawUrl);
        if (ytId) {
          source = 'youtube';
          sourceUri = `youtube:video:${ytId}`;
        } else if (rawUrl.startsWith('https://') || rawUrl.startsWith('http://')) {
          source = 'catalog';
          sourceUri = rawUrl;
        } else {
          sendJson(res, 400, {
            error: 'Envie um arquivo de áudio (MP3/M4A/WAV) ou um link válido do YouTube.',
          });
          return;
        }
      } else {
        sendJson(res, 400, {
          error: 'Selecione um arquivo de áudio (MP3/M4A/WAV) ou cole o link da música.',
        });
        return;
      }

      const record = {
        id,
        creatorId,
        creatorName,
        creatorPhotoUrl,
        title,
        genre,
        source,
        sourceUri,
        artworkUrl: artworkUrl || creatorPhotoUrl,
        lyrics,
        durationMs,
        createdAt: new Date().toISOString(),
      };

      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        const dbResp = await fetch(
          `${SUPABASE_URL}/rest/v1/zynk_creator_tracks`,
          {
            method: 'POST',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({
              id: record.id,
              creator_id: record.creatorId,
              creator_name: record.creatorName,
              creator_photo_url: record.creatorPhotoUrl,
              title: record.title,
              genre: record.genre,
              source: record.source,
              source_uri: record.sourceUri,
              artwork_url: record.artworkUrl,
              lyrics: record.lyrics,
              duration_ms: record.durationMs,
              created_at: record.createdAt,
            }),
          },
        );
        if (!dbResp.ok) {
          const txt = await dbResp.text().catch(() => '');
          sendJson(res, 502, {
            error: `Falha ao salvar música no Supabase: ${txt || dbResp.status}`,
          });
          return;
        }
      }

      creatorTracks.set(record.id, record);
      searchCache.clear();
      lyricsCache.clear();
      // Notify followers of this creator about the new release
      const followers = getFollowersOf(creatorId);
      for (const fid of followers) {
        notificationsMod
          .createNotification({
            recipientId: fid,
            type: 'creator_track',
            actorId: creatorId,
            actorName: record.creatorName,
            actorPhotoUrl: record.creatorPhotoUrl || record.artworkUrl || null,
            title: 'Novo lançamento',
            body: `${record.creatorName} publicou "${record.title}".`,
            targetRoute: `/user/${creatorId}`,
          })
          .catch(() => {});
      }
      sendJson(res, 200, { ok: true, track: mapCreatorTrackToZynkTrack(record) });
      return;
    }

    if (url.pathname.startsWith('/api/creators/tracks/') && req.method === 'DELETE') {
      await ensureCreatorsLoaded();
      const id = decodeURIComponent(
        url.pathname.replace('/api/creators/tracks/', '').trim(),
      );
      const creatorId = (url.searchParams.get('creatorId') || '').trim();
      const existing = creatorTracks.get(id);
      if (existing && creatorId && existing.creatorId !== creatorId) {
        sendJson(res, 403, { error: 'Você só pode remover suas próprias músicas.' });
        return;
      }
      creatorTracks.delete(id);
      searchCache.clear();
      lyricsCache.clear();
      if (SUPABASE_URL && SUPABASE_ANON_KEY) {
        try {
          const delUrl = new URL(`${SUPABASE_URL}/rest/v1/zynk_creator_tracks`);
          delUrl.searchParams.set('id', `eq.${id}`);
          await fetch(delUrl, {
            method: 'DELETE',
            headers: {
              apikey: SUPABASE_ANON_KEY,
              Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
            },
          });
        } catch (_) {}
      }
      sendJson(res, 200, { ok: true });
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
      await ensureCreatorsLoaded();
      const normTitle = normalizeText(title);
      const normArtist = normalizeText(artist);
      for (const ct of creatorTracks.values()) {
        if (!ct.lyrics || !String(ct.lyrics).trim()) continue;
        const ctTitle = normalizeText(ct.title || '');
        const ctArtist = normalizeText(ct.creatorName || '');
        if (ctTitle === normTitle && (!normArtist || ctArtist === normArtist)) {
          const synced = parseLrcLines(ct.lyrics);
          const plain = String(ct.lyrics).trim();
          sendJson(res, 200, {
            found: true,
            synced,
            plain,
            instrumental: false,
          });
          return;
        }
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
      closedJamCodes.delete(code);
      sendJson(res, 200, serializeJamRoom(room));
      return;
    }

    if (url.pathname.startsWith('/api/jam/')) {
      cleanupStaleJamRooms();
      const parts = url.pathname.replace('/api/jam/', '').split('/').filter(Boolean);
      const code = (parts[0] || '').toUpperCase().trim();
      const action = parts[1] || '';
      let room = jamRooms.get(code);
      const isValidJamCode = /^ZYNK-\d{4}$/.test(code);
      const wasExplicitlyClosed = closedJamCodes.has(code);

      // Transparent recovery if Render restarted/slept while music was paused:
      // re-hydrate the room under the SAME code on /state or /sync (unless explicitly closed via /leave).
      if (!room && isValidJamCode && !wasExplicitlyClosed && req.method === 'POST' && (action === 'state' || action === 'sync')) {
        const body = await readJsonBody(req);
        const now = Date.now();
        const mId = String(body.memberId || '').trim();
        const mName = String(body.userName || (action === 'state' ? 'Anfitrião' : 'Ouvinte')).trim() || 'Ouvinte';
        const mPhoto = body.photoUrl ? String(body.photoUrl).trim() : null;
        if (mId) {
          const memberMap = new Map();
          memberMap.set(mId, {
            id: mId,
            name: mName,
            photoUrl: mPhoto,
            isHost: action === 'state',
            lastSeenMs: now,
          });
          room = {
            code,
            hostId: action === 'state' ? mId : '',
            hostName: action === 'state' ? mName : 'Reconectando...',
            memberMap,
            currentTrack: action === 'state' ? (body.currentTrack || null) : null,
            isPlaying: action === 'state' ? Boolean(body.isPlaying) : false,
            positionMs: action === 'state' ? Math.max(0, Number(body.positionMs || 0)) : 0,
            stateTimestampMs: now,
            sharedQueue: Array.isArray(body.sharedQueue) ? body.sharedQueue : [],
            version: 1,
            updatedAt: now,
            recoveringUntilMs: action === 'state' ? 0 : now + 15000,
          };
          jamRooms.set(code, room);
          sendJson(res, 200, serializeJamRoom(room));
          return;
        }
      }

      if (!room && isValidJamCode && !wasExplicitlyClosed && !action && req.method === 'GET') {
        const mId = (url.searchParams.get('memberId') || '').trim();
        const mName = (url.searchParams.get('userName') || '').trim() || 'Ouvinte';
        if (mId) {
          const now = Date.now();
          const memberMap = new Map();
          memberMap.set(mId, {
            id: mId,
            name: mName,
            photoUrl: null,
            isHost: false,
            lastSeenMs: now,
          });
          room = {
            code,
            hostId: '',
            hostName: 'Reconectando...',
            memberMap,
            currentTrack: null,
            isPlaying: false,
            positionMs: 0,
            stateTimestampMs: now,
            sharedQueue: [],
            version: 1,
            updatedAt: now,
            recoveringUntilMs: now + 15000,
          };
          jamRooms.set(code, room);
          sendJson(res, 200, serializeJamRoom(room));
          return;
        }
      }

      if (!room) {
        sendJson(res, 404, {
          error: `Sala "${code}" não encontrada ou expirada.`,
          closed: wasExplicitlyClosed,
        });
        return;
      }

      if (!action && req.method === 'GET') {
        const now = Date.now();
        const mId = (url.searchParams.get('memberId') || '').trim();
        const mName = (url.searchParams.get('userName') || '').trim();
        if (mId) {
          const existing = room.memberMap.get(mId);
          if (existing) {
            existing.lastSeenMs = now;
            if (mName) existing.name = mName;
          } else if (mName) {
            room.memberMap.set(mId, {
              id: mId,
              name: mName,
              photoUrl: null,
              isHost: mId === room.hostId,
              lastSeenMs: now,
            });
          }
          room.updatedAt = now;
        }
        const serialized = serializeJamRoom(room);
        sendJson(res, 200, serialized);
        return;
      }

      if (action === 'sync' && req.method === 'POST') {
        const now = Date.now();
        const body = await readJsonBody(req);
        const mId = String(body.memberId || '').trim();
        const mName = String(body.userName || '').trim();
        const mPhoto = body.photoUrl !== undefined ? (body.photoUrl ? String(body.photoUrl).trim() : null) : undefined;
        if (mId) {
          const existing = room.memberMap.get(mId);
          if (existing) {
            existing.lastSeenMs = now;
            if (mName) existing.name = mName;
            if (mPhoto !== undefined) existing.photoUrl = mPhoto;
          } else if (mName) {
            room.memberMap.set(mId, {
              id: mId,
              name: mName,
              photoUrl: mPhoto || null,
              isHost: mId === room.hostId,
              lastSeenMs: now,
            });
          }
          room.updatedAt = now;
        }
        const serialized = serializeJamRoom(room);
        sendJson(res, 200, serialized);
        return;
      }

      if (action === 'transfer-host' && req.method === 'POST') {
        const body = await readJsonBody(req);
        const requesterId = String(body.memberId || '').trim();
        const newHostId = String(body.newHostId || '').trim();
        if (!requesterId || requesterId !== room.hostId) {
          sendJson(res, 403, { error: 'Apenas o anfitrião atual pode passar o controle.' });
          return;
        }
        const target = room.memberMap.get(newHostId);
        if (!target) {
          sendJson(res, 404, { error: 'Participante não encontrado na sala.' });
          return;
        }
        room.hostId = target.id;
        room.hostName = target.name;
        for (const m of room.memberMap.values()) {
          m.isHost = m.id === target.id;
        }
        room.version += 1;
        room.updatedAt = Date.now();
        const prevHost = room.memberMap.get(requesterId);
        notificationsMod
          .createNotification({
            recipientId: target.id,
            type: 'jam_host',
            actorId: requesterId,
            actorName: prevHost?.name || 'Anfitrião',
            actorPhotoUrl: prevHost?.photoUrl || null,
            title: 'Controle da Zynk Jam',
            body: `${prevHost?.name || 'O anfitrião'} passou o controle de Host da sala ${room.code} para você.`,
            targetRoute: '/home',
          })
          .catch(() => {});
        sendJson(res, 200, serializeJamRoom(room));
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
        const incomingName = body.userName ? String(body.userName).trim() : '';
        const incomingPhoto = body.photoUrl !== undefined
          ? (body.photoUrl ? String(body.photoUrl).trim() : null)
          : undefined;
        let existing = room.memberMap.get(mId);
        if (existing) {
          existing.lastSeenMs = now;
          if (incomingName) {
            existing.name = incomingName;
            if (mId === room.hostId) room.hostName = existing.name;
          }
          if (incomingPhoto !== undefined) {
            existing.photoUrl = incomingPhoto;
          }
        } else if (mId) {
          // Re-add host/member if they came back after a long pause or server recovery
          const reclaimedHost = !room.hostId || room.hostId === mId;
          if (reclaimedHost) {
            room.hostId = mId;
            if (incomingName) room.hostName = incomingName;
          }
          existing = {
            id: mId,
            name: incomingName || room.hostName || 'Anfitrião',
            photoUrl: incomingPhoto || null,
            isHost: mId === room.hostId,
            lastSeenMs: now,
          };
          room.memberMap.set(mId, existing);
        }
        // If room was provisionally re-hydrated by a listener after restart,
        // let the real host reclaim hostId immediately on their first /state heartbeat.
        if ((!room.hostId || (room.recoveringUntilMs && now < room.recoveringUntilMs)) && mId) {
          room.hostId = mId;
          room.hostName = existing?.name || incomingName || 'Anfitrião';
          room.recoveringUntilMs = 0;
          for (const m of room.memberMap.values()) {
            m.isHost = m.id === mId;
          }
        }
        room.updatedAt = now;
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
          closedJamCodes.set(code, Date.now());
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

      // Always include independent Zynk Creators and their original tracks in Search!
      tasks.push(
        (async () => {
          await ensureCreatorsLoaded();
          const normQ = normalizeText(q);
          if (!normQ) return;
          const matchedCreatorTracks = [...creatorTracks.values()].filter(
            (t) =>
              normalizeText(t.title).includes(normQ) ||
              normalizeText(t.creatorName).includes(normQ) ||
              normalizeText(t.genre).includes(normQ),
          );
          if (matchedCreatorTracks.length > 0) {
            tracks.unshift(...matchedCreatorTracks.map(mapCreatorTrackToZynkTrack));
            const creatorMap = new Map();
            for (const ct of matchedCreatorTracks) {
              if (!creatorMap.has(ct.creatorId)) {
                creatorMap.set(ct.creatorId, {
                  id: `creator::${ct.creatorId}`,
                  name: `${ct.creatorName} (Criador Zynk)`,
                  pictureUrl: ct.creatorPhotoUrl || ct.artworkUrl || null,
                  bannerUrl: ct.creatorPhotoUrl || ct.artworkUrl || null,
                  fans: getFollowersOf(ct.creatorId).length,
                  albums: matchedCreatorTracks.filter(
                    (x) => x.creatorId === ct.creatorId,
                  ).length,
                });
              }
            }
            artists.unshift(...creatorMap.values());
          }
        })(),
      );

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
