import crypto from 'node:crypto';

const ADMIN_COOKIE_NAME = 'zynk_admin_session';
const SESSION_TTL_SEC = 60 * 60 * 24 * 7; // 7 days
const ONLINE_WINDOW_MS = 1000 * 60 * 5; // 5 minutes
const DAY_MS = 1000 * 60 * 60 * 24;
const WEEK_MS = DAY_MS * 7;
const SUPABASE_UPSERT_INTERVAL_MS = 1000 * 60 * 5; // 1 write per 5 min per client

export function createAdminStatsModule({
  adminKey,
  supabaseUrl,
  supabaseAnonKey,
  githubRepo,
  ensureDataLoaded,
  lookupUserDisplayName,
  getActiveJams,
  getListeningNow,
  getSocialCount,
  getCreatorTracksCount,
  getCollabPlaylistsCount,
  readJsonBody,
  sendJson,
}) {
  const activeClients = new Map(); // clientId -> session record
  const lastDbWriteMs = new Map(); // clientId -> timestamp
  const ipToCanonicalId = new Map(); // anonHash -> { clientId, seenAt }
  const loginAttempts = new Map(); // ip -> { count, resetAt }
  let githubStatsCache = null;

  function parseCookies(req) {
    const raw = String(req.headers.cookie || '');
    const out = {};
    for (const part of raw.split(';')) {
      const idx = part.indexOf('=');
      if (idx === -1) continue;
      const k = part.slice(0, idx).trim();
      const v = part.slice(idx + 1).trim();
      if (k) out[k] = decodeURIComponent(v);
    }
    return out;
  }

  function safeEqual(a, b) {
    const bufA = Buffer.from(String(a || ''), 'utf8');
    const bufB = Buffer.from(String(b || ''), 'utf8');
    if (bufA.length === 0 || bufA.length !== bufB.length) return false;
    return crypto.timingSafeEqual(bufA, bufB);
  }

  function signSessionToken(expMs) {
    const payload = `zynk-admin:${expMs}`;
    const sig = crypto
      .createHmac('sha256', adminKey)
      .update(payload)
      .digest('hex');
    return `${expMs}.${sig}`;
  }

  function verifySessionToken(token) {
    if (!adminKey || !token || typeof token !== 'string') return false;
    const parts = token.split('.');
    if (parts.length !== 2) return false;
    const expMs = Number(parts[0]);
    if (!Number.isFinite(expMs) || Date.now() > expMs) return false;
    const expected = signSessionToken(expMs);
    return safeEqual(token, expected);
  }

  function isAuthorized(req) {
    if (!adminKey) return false;
    const headerKey = String(req.headers['x-admin-key'] || '').trim();
    if (headerKey && safeEqual(headerKey, adminKey)) return true;
    const cookies = parseCookies(req);
    return verifySessionToken(cookies[ADMIN_COOKIE_NAME]);
  }

  function getClientIp(req) {
    const fwd = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
    return fwd || req.socket?.remoteAddress || 'unknown';
  }

  function checkRateLimit(ip) {
    const now = Date.now();
    const rec = loginAttempts.get(ip);
    if (!rec || now > rec.resetAt) {
      return { allowed: true };
    }
    if (rec.count >= 8) {
      return { allowed: false, retryAfterSec: Math.ceil((rec.resetAt - now) / 1000) };
    }
    return { allowed: true };
  }

  function recordFailedLogin(ip) {
    const now = Date.now();
    const rec = loginAttempts.get(ip);
    if (!rec || now > rec.resetAt) {
      loginAttempts.set(ip, { count: 1, resetAt: now + 1000 * 60 * 15 });
    } else {
      rec.count += 1;
    }
  }

  function clearFailedLogin(ip) {
    loginAttempts.delete(ip);
  }

  function normalizePlatform(raw) {
    const p = String(raw || '').toLowerCase().trim();
    if (p === 'windows' || p === 'win' || p === 'pc') return 'windows';
    if (p === 'android') return 'android';
    if (p === 'ios') return 'ios';
    if (p === 'ios-web' || p === 'iphone-web') return 'ios-web';
    if (p === 'web-app' || p === 'pwa') return 'web-app';
    if (p === 'website' || p === 'site') return 'website';
    if (p === 'app') return 'app';
    return 'other';
  }

  function inferPlatformFromRequest(req, url) {
    const ua = String(req.headers['user-agent'] || '');
    const ref = String(req.headers.referer || '');
    if (ref.includes('/app') || url.pathname === '/app' || url.pathname.startsWith('/app/')) {
      return /iphone|ipad|ipod/i.test(ua) ? 'ios-web' : 'web-app';
    }
    if (/dart\//i.test(ua)) {
      if (/android/i.test(ua)) return 'android';
      if (/windows/i.test(ua)) return 'windows';
      if (/ios|iphone|ipad/i.test(ua)) return 'ios';
      return 'app';
    }
    if (/iphone|ipad|ipod/i.test(ua)) return 'ios-web';
    if (/android/i.test(ua)) return 'android';
    if (url.pathname === '/' || ref.endsWith('/')) return 'website';
    return 'other';
  }

  function platformPriority(p) {
    switch (p) {
      case 'windows':
      case 'android':
      case 'ios':
      case 'ios-web':
      case 'web-app':
        return 3;
      case 'website':
        return 2;
      case 'app':
        return 1;
      default:
        return 0;
    }
  }

  function recordClientPresence({ clientId, platform, appVersion = '', userId = null, displayName = null }) {
    if (!clientId) return;
    const now = Date.now();
    const prev = activeClients.get(clientId);
    const nextPlat = normalizePlatform(platform);
    const chosenPlat =
      prev && platformPriority(prev.platform) > platformPriority(nextPlat)
        ? prev.platform
        : nextPlat;
    const resolvedName =
      displayName ||
      prev?.displayName ||
      (userId && lookupUserDisplayName ? lookupUserDisplayName(userId) : null) ||
      null;
    const rec = {
      clientId,
      platform: chosenPlat,
      appVersion: String(appVersion || prev?.appVersion || '').trim().slice(0, 24),
      userId: userId ? String(userId).trim().slice(0, 80) : (prev?.userId || null),
      displayName: resolvedName ? String(resolvedName).trim().slice(0, 60) : null,
      firstSeenMs: prev?.firstSeenMs || now,
      lastSeenMs: now,
      visitsCount: (prev?.visitsCount || 0) + 1,
    };
    activeClients.set(clientId, rec);
    if (activeClients.size > 5000) {
      const firstKey = activeClients.keys().next().value;
      if (firstKey) activeClients.delete(firstKey);
    }
    persistClientSession(rec);
  }

  function computeAnonHash(req) {
    const ip = getClientIp(req);
    const ua = String(req.headers['user-agent'] || '');
    return crypto
      .createHash('sha256')
      .update(`${ip}|${ua}`)
      .digest('hex')
      .slice(0, 16);
  }

  // Passive presence tracker so installed apps (v1.4.0 and older) and web visitors
  // show up in "Online agora" automatically on any real API/page request without duplicates.
  function trackPassiveRequest(req, url) {
    const p = url.pathname || '/';
    if (
      p === '/admin' ||
      p === '/admin/' ||
      p.startsWith('/api/admin/') ||
      p === '/api/metrics/ping' ||
      p === '/health' ||
      p === '/favicon.ico' ||
      p.startsWith('/assets/') ||
      p.endsWith('.css') ||
      p.endsWith('.js') ||
      p.endsWith('.png') ||
      p.endsWith('.webmanifest')
    ) {
      return;
    }
    if (p !== '/' && p !== '/app' && p !== '/app/' && !p.startsWith('/api/')) {
      return;
    }
    const ua = String(req.headers['user-agent'] || '');
    if (/bot|crawler|spider|render|uptime|healthcheck|curl|powershell/i.test(ua)) {
      return;
    }
    const userId =
      (url.searchParams.get('userId') ||
        url.searchParams.get('memberId') ||
        url.searchParams.get('followerId') ||
        url.searchParams.get('userKey') ||
        '').trim() || null;
    const userName = (url.searchParams.get('userName') || '').trim() || null;
    const anonHash = computeAnonHash(req);
    const now = Date.now();
    const mapped = ipToCanonicalId.get(anonHash);
    let clientId;
    if (userId) {
      clientId = `u_${userId}`;
      ipToCanonicalId.set(anonHash, { clientId, seenAt: now });
    } else if (mapped && now - mapped.seenAt < 1000 * 60 * 30) {
      // Reuse the already-known authenticated/ping client for this same device
      clientId = mapped.clientId;
      mapped.seenAt = now;
    } else {
      clientId = `net_${anonHash}`;
    }
    const platform = inferPlatformFromRequest(req, url);
    recordClientPresence({
      clientId,
      platform,
      userId,
      displayName: userName,
    });
  }

  async function persistClientSession(rec) {
    if (!supabaseUrl || !supabaseAnonKey) return;
    const lastWrite = lastDbWriteMs.get(rec.clientId) || 0;
    const now = Date.now();
    if (now - lastWrite < SUPABASE_UPSERT_INTERVAL_MS) return;
    lastDbWriteMs.set(rec.clientId, now);
    try {
      await fetch(`${supabaseUrl}/rest/v1/zynk_client_sessions?on_conflict=client_id`, {
        method: 'POST',
        headers: {
          apikey: supabaseAnonKey,
          Authorization: `Bearer ${supabaseAnonKey}`,
          'Content-Type': 'application/json',
          Prefer: 'resolution=merge-duplicates',
        },
        body: JSON.stringify({
          client_id: rec.clientId,
          platform: rec.platform,
          app_version: rec.appVersion || '',
          user_id: rec.userId || null,
          display_name: rec.displayName || null,
          last_seen_at: new Date(rec.lastSeenMs).toISOString(),
        }),
      });
    } catch (_) {}
  }

  async function fetchSupabaseCount(table) {
    if (!supabaseUrl || !supabaseAnonKey) return null;
    try {
      const resp = await fetch(`${supabaseUrl}/rest/v1/${table}?select=*&limit=1`, {
        headers: {
          apikey: supabaseAnonKey,
          Authorization: `Bearer ${supabaseAnonKey}`,
          Prefer: 'count=exact',
        },
      });
      if (!resp.ok) return null;
      const range = resp.headers.get('content-range') || '';
      const totalStr = range.split('/')[1];
      const parsed = Number(totalStr);
      return Number.isFinite(parsed) ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  async function fetchSupabaseSessions() {
    if (!supabaseUrl || !supabaseAnonKey) return [];
    try {
      const resp = await fetch(
        `${supabaseUrl}/rest/v1/zynk_client_sessions?select=client_id,platform,app_version,user_id,display_name,first_seen_at,last_seen_at&order=last_seen_at.desc&limit=1000`,
        {
          headers: {
            apikey: supabaseAnonKey,
            Authorization: `Bearer ${supabaseAnonKey}`,
          },
        },
      );
      if (!resp.ok) return [];
      const rows = await resp.json();
      return Array.isArray(rows) ? rows : [];
    } catch (_) {
      return [];
    }
  }

  async function fetchRecentFeedbacks() {
    if (!supabaseUrl || !supabaseAnonKey) return [];
    try {
      const resp = await fetch(
        `${supabaseUrl}/rest/v1/zynk_feedback?select=id,user_name,category,message,platform,app_version,created_at&order=created_at.desc&limit=10`,
        {
          headers: {
            apikey: supabaseAnonKey,
            Authorization: `Bearer ${supabaseAnonKey}`,
          },
        },
      );
      if (!resp.ok) return [];
      const rows = await resp.json();
      return Array.isArray(rows) ? rows : [];
    } catch (_) {
      return [];
    }
  }

  async function fetchGithubDownloads() {
    const now = Date.now();
    if (githubStatsCache && now < githubStatsCache.expiresAt) {
      return githubStatsCache.data;
    }
    const result = {
      total: 0,
      byPlatform: { windows: 0, android: 0, ios: 0 },
      releases: [],
      rateLimited: false,
    };
    if (!githubRepo) return result;
    try {
      const ghToken = (process.env.GITHUB_TOKEN || '').trim();
      const ghHeaders = {
        Accept: 'application/vnd.github+json',
        'User-Agent': 'ZynkMusic-Admin/1.0',
        ...(ghToken ? { Authorization: `Bearer ${ghToken}` } : {}),
      };
      const resp = await fetch(
        `https://api.github.com/repos/${githubRepo}/releases?per_page=15`,
        { headers: ghHeaders },
      );
      if (resp.ok) {
        const list = await resp.json();
        if (Array.isArray(list)) {
          for (const rel of list) {
            if (!rel || rel.draft) continue;
            const assets = Array.isArray(rel.assets) ? rel.assets : [];
            let relWin = 0;
            let relAnd = 0;
            let relIos = 0;
            for (const a of assets) {
              const name = String(a.name || '').toLowerCase();
              const count = Number(a.download_count || 0);
              if (name.endsWith('.exe') || name.includes('windows')) {
                relWin += count;
              } else if (name.endsWith('.apk')) {
                relAnd += count;
              } else if (name.endsWith('.ipa')) {
                relIos += count;
              }
            }
            const relTotal = relWin + relAnd + relIos;
            result.total += relTotal;
            result.byPlatform.windows += relWin;
            result.byPlatform.android += relAnd;
            result.byPlatform.ios += relIos;
            result.releases.push({
              tag: String(rel.tag_name || ''),
              publishedAt: rel.published_at || null,
              windows: relWin,
              android: relAnd,
              ios: relIos,
              total: relTotal,
            });
          }
          // Only cache valid responses (15 min TTL to avoid GitHub public rate limits)
          githubStatsCache = { data: result, expiresAt: now + 1000 * 60 * 15 };
          return result;
        }
      } else {
        // On GitHub 403 rate-limit, keep last known good stats instead of showing 0!
        if (githubStatsCache?.data && githubStatsCache.data.total > 0) {
          githubStatsCache.expiresAt = now + 1000 * 60 * 5;
          return githubStatsCache.data;
        }
        result.rateLimited = resp.status === 403 || resp.status === 429;
      }
    } catch (_) {
      if (githubStatsCache?.data && githubStatsCache.data.total > 0) {
        return githubStatsCache.data;
      }
    }
    return result;
  }

  async function buildStatsPayload() {
    if (ensureDataLoaded) {
      try {
        await ensureDataLoaded();
      } catch (_) {}
    }
    const now = Date.now();
    const [dbSessions, github, profilesCount, backupsCount, feedbacksCount, recentFeedbacks] =
      await Promise.all([
        fetchSupabaseSessions(),
        fetchGithubDownloads(),
        fetchSupabaseCount('zynk_social_profiles'),
        fetchSupabaseCount('zynk_user_backups'),
        fetchSupabaseCount('zynk_feedback'),
        fetchRecentFeedbacks(),
      ]);

    const merged = new Map();
    const upsertDedup = (entry) => {
      const uid = entry.userId ? String(entry.userId).trim() : '';
      const cleanName = entry.displayName ? String(entry.displayName).trim() : '';
      const dedupKey = uid
        ? `user:${uid}`
        : (cleanName && cleanName.toLowerCase() !== 'convidado'
            ? `name:${cleanName.toLowerCase()}`
            : `cid:${entry.clientId}`);
      const prev = merged.get(dedupKey);
      if (!prev) {
        merged.set(dedupKey, {
          clientId: entry.clientId,
          platform: normalizePlatform(entry.platform),
          appVersion: String(entry.appVersion || '').trim(),
          userId: uid || null,
          displayName: cleanName || null,
          lastSeenMs: entry.lastSeenMs || 0,
        });
        return;
      }
      const nextPlat = normalizePlatform(entry.platform);
      const chosenPlat =
        platformPriority(nextPlat) > platformPriority(prev.platform)
          ? nextPlat
          : (platformPriority(nextPlat) === platformPriority(prev.platform) &&
              (entry.lastSeenMs || 0) >= prev.lastSeenMs
              ? nextPlat
              : prev.platform);
      merged.set(dedupKey, {
        clientId: prev.clientId,
        platform: chosenPlat,
        appVersion: String(entry.appVersion || '').trim() || prev.appVersion,
        userId: prev.userId || uid || null,
        displayName: prev.displayName || cleanName || null,
        lastSeenMs: Math.max(prev.lastSeenMs || 0, entry.lastSeenMs || 0),
      });
    };

    for (const row of dbSessions) {
      const id = String(row.client_id || '').trim();
      if (!id) continue;
      upsertDedup({
        clientId: id,
        platform: row.platform,
        appVersion: row.app_version,
        userId: row.user_id || null,
        displayName:
          row.display_name ||
          (row.user_id && lookupUserDisplayName ? lookupUserDisplayName(row.user_id) : null),
        lastSeenMs: Date.parse(row.last_seen_at || '') || 0,
      });
    }
    for (const [id, mem] of activeClients.entries()) {
      upsertDedup({
        clientId: id,
        platform: mem.platform,
        appVersion: mem.appVersion,
        userId: mem.userId,
        displayName:
          mem.displayName ||
          (mem.userId && lookupUserDisplayName ? lookupUserDisplayName(mem.userId) : null),
        lastSeenMs: mem.lastSeenMs,
      });
    }

    const onlineByPlatform = {
      windows: 0,
      android: 0,
      ios: 0,
      app: 0,
      'ios-web': 0,
      'web-app': 0,
      website: 0,
      other: 0,
    };
    let onlineNow = 0;
    let unique24h = 0;
    let unique7d = 0;

    const allSessions = [...merged.values()];
    for (const s of allSessions) {
      const age = now - (s.lastSeenMs || 0);
      if (age <= ONLINE_WINDOW_MS) {
        onlineNow += 1;
        onlineByPlatform[s.platform] = (onlineByPlatform[s.platform] || 0) + 1;
      }
      if (age <= DAY_MS) unique24h += 1;
      if (age <= WEEK_MS) unique7d += 1;
    }

    allSessions.sort((a, b) => (b.lastSeenMs || 0) - (a.lastSeenMs || 0));
    const recentSessions = allSessions.slice(0, 25).map((s) => ({
      platform: s.platform,
      appVersion: s.appVersion,
      displayName: s.displayName || (s.userId ? 'Conta logada' : 'Convidado'),
      isOnline: now - (s.lastSeenMs || 0) <= ONLINE_WINDOW_MS,
      lastSeenAt: s.lastSeenMs ? new Date(s.lastSeenMs).toISOString() : null,
    }));

    return {
      generatedAt: new Date(now).toISOString(),
      onlineNow,
      onlineByPlatform,
      unique24h,
      unique7d,
      uniqueTotal: allSessions.length,
      counts: {
        profiles: profilesCount ?? getSocialCount(),
        backups: backupsCount ?? 0,
        creatorTracks: getCreatorTracksCount(),
        collabPlaylists: getCollabPlaylistsCount(),
        feedbacks: feedbacksCount ?? recentFeedbacks.length,
      },
      activeJams: getActiveJams(),
      listeningNow: getListeningNow(),
      recentSessions,
      recentFeedbacks,
      githubDownloads: github,
      supabaseSessionsEnabled: dbSessions.length > 0 || Boolean(supabaseUrl && supabaseAnonKey),
    };
  }

  async function handleRequest(req, res, url) {
    if (url.pathname === '/api/metrics/ping' && req.method === 'POST') {
      try {
        const body = await readJsonBody(req);
        const clientId = String(body.clientId || '').trim().slice(0, 80);
        if (clientId) {
          const anonHash = computeAnonHash(req);
          const canonicalId = body.userId ? `u_${String(body.userId).trim()}` : clientId;
          ipToCanonicalId.set(anonHash, { clientId: canonicalId, seenAt: Date.now() });
          recordClientPresence({
            clientId: canonicalId,
            platform: body.platform,
            appVersion: body.appVersion,
            userId: body.userId || null,
            displayName: body.displayName || null,
          });
        }
      } catch (_) {}
      res.writeHead(204);
      res.end();
      return true;
    }

    if (url.pathname === '/api/admin/login' && req.method === 'POST') {
      if (!adminKey) {
        sendJson(res, 503, { error: 'ADMIN_STATS_KEY não configurada no servidor.' });
        return true;
      }
      const ip = getClientIp(req);
      const rl = checkRateLimit(ip);
      if (!rl.allowed) {
        sendJson(res, 429, {
          error: `Muitas tentativas. Tente novamente em ${rl.retryAfterSec}s.`,
        });
        return true;
      }
      const body = await readJsonBody(req);
      const key = String(body.key || '').trim();
      if (!safeEqual(key, adminKey)) {
        recordFailedLogin(ip);
        sendJson(res, 401, { error: 'Chave inválida.' });
        return true;
      }
      clearFailedLogin(ip);
      const expMs = Date.now() + SESSION_TTL_SEC * 1000;
      const token = signSessionToken(expMs);
      const isHttps =
        String(req.headers['x-forwarded-proto'] || '').includes('https') ||
        req.socket?.encrypted;
      const cookieFlags = [
        `${ADMIN_COOKIE_NAME}=${encodeURIComponent(token)}`,
        'HttpOnly',
        'Path=/',
        'SameSite=Strict',
        `Max-Age=${SESSION_TTL_SEC}`,
        ...(isHttps ? ['Secure'] : []),
      ].join('; ');
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Set-Cookie': cookieFlags,
        'Cache-Control': 'no-store',
      });
      res.end(JSON.stringify({ ok: true }));
      return true;
    }

    if (url.pathname === '/api/admin/logout' && req.method === 'POST') {
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Set-Cookie': `${ADMIN_COOKIE_NAME}=; HttpOnly; Path=/; SameSite=Strict; Max-Age=0`,
        'Cache-Control': 'no-store',
      });
      res.end(JSON.stringify({ ok: true }));
      return true;
    }

    if (url.pathname === '/api/admin/stats' && req.method === 'GET') {
      if (!adminKey) {
        sendJson(res, 503, { error: 'ADMIN_STATS_KEY não configurada.' });
        return true;
      }
      if (!isAuthorized(req)) {
        sendJson(res, 401, { error: 'Acesso negado.' });
        return true;
      }
      const stats = await buildStatsPayload();
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Robots-Tag': 'noindex, nofollow',
      });
      res.end(JSON.stringify(stats));
      return true;
    }

    if ((url.pathname === '/admin' || url.pathname === '/admin/') && req.method === 'GET') {
      const configured = Boolean(adminKey);
      const authed = configured && isAuthorized(req);
      res.writeHead(configured ? 200 : 503, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Robots-Tag': 'noindex, nofollow',
      });
      res.end(renderAdminHtml({ configured, authed }));
      return true;
    }

    return false;
  }

  return { handleRequest, trackPassiveRequest };
}

function renderAdminHtml({ configured, authed }) {
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta name="robots" content="noindex, nofollow" />
  <title>Zynk Music — Painel Privado</title>
  <style>
    :root {
      --bg: #080b12;
      --card: #111624;
      --border: rgba(255,255,255,0.08);
      --text: #eef2ff;
      --muted: #94a3b8;
      --accent: #00e5ff;
      --green: #22c55e;
      --danger: #ef4444;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: radial-gradient(circle at top right, rgba(0,229,255,0.08), transparent 40%), var(--bg);
      color: var(--text);
      min-height: 100vh;
    }
    .wrap { max-width: 1120px; margin: 0 auto; padding: 24px 18px 64px; }
    .topbar { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 24px; }
    .brand { display: flex; align-items: center; gap: 12px; }
    .brand img { width: 34px; height: 34px; border-radius: 9px; }
    .brand h1 { font-size: 20px; margin: 0; }
    .brand small { color: var(--muted); display: block; font-size: 12px; }
    .actions { display: flex; gap: 8px; align-items: center; }
    button {
      background: rgba(255,255,255,0.06);
      color: var(--text);
      border: 1px solid var(--border);
      padding: 9px 14px;
      border-radius: 10px;
      font-weight: 600;
      cursor: pointer;
      font-size: 13px;
    }
    button.primary { background: var(--accent); color: #05131c; border-color: transparent; }
    button:hover { opacity: 0.9; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(175px, 1fr)); gap: 14px; margin-bottom: 20px; }
    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 16px;
      padding: 18px;
    }
    .kpi-label { font-size: 12px; color: var(--muted); text-transform: uppercase; letter-spacing: 0.06em; }
    .kpi-val { font-size: 30px; font-weight: 800; margin-top: 6px; }
    .kpi-sub { font-size: 12px; color: var(--muted); margin-top: 6px; }
    .dot { display: inline-block; width: 8px; height: 8px; border-radius: 50%; background: var(--green); margin-right: 6px; }
    .cols { display: grid; grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); gap: 16px; margin-bottom: 16px; }
    h2 { font-size: 15px; margin: 0 0 12px; font-weight: 700; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; }
    th, td { text-align: left; padding: 8px 6px; border-bottom: 1px solid var(--border); }
    th { color: var(--muted); font-weight: 600; font-size: 11px; text-transform: uppercase; }
    .pill {
      display: inline-block; padding: 2px 8px; border-radius: 999px;
      font-size: 11px; font-weight: 700; background: rgba(0,229,255,0.12); color: var(--accent);
    }
    .pill.live { background: rgba(34,197,94,0.16); color: #4ade80; }
    .muted { color: var(--muted); font-size: 13px; }
    .login-box { max-width: 380px; margin: 14vh auto 0; }
    .login-box input {
      width: 100%; padding: 12px 14px; border-radius: 10px; border: 1px solid var(--border);
      background: rgba(255,255,255,0.04); color: var(--text); font-size: 14px; margin: 12px 0;
    }
    .err { color: var(--danger); font-size: 13px; margin-top: 8px; min-height: 18px; }
    .list-item { padding: 9px 0; border-bottom: 1px solid var(--border); font-size: 13px; }
    .list-item:last-child { border-bottom: none; }
  </style>
</head>
<body>
  <div class="wrap">
    ${
      !configured
        ? `<div class="card login-box">
             <h2>Painel desativado</h2>
             <p class="muted">Defina a variável de ambiente <code>ADMIN_STATS_KEY</code> no Render para liberar seu acesso privado.</p>
           </div>`
        : !authed
          ? `<div class="card login-box">
               <div class="brand" style="margin-bottom:14px">
                 <img src="/assets/zynk_icon.png" alt="Zynk" />
                 <div><h1>Zynk Music Admin</h1><small>Acesso exclusivo do criador</small></div>
               </div>
               <form id="login-form">
                 <label class="kpi-label" for="admin-key">Chave privada</label>
                 <input id="admin-key" type="password" autocomplete="current-password" placeholder="Digite sua chave secreta" required />
                 <button type="submit" class="primary" style="width:100%">Entrar</button>
                 <div class="err" id="login-err"></div>
               </form>
             </div>
             <script>
               document.getElementById('login-form').addEventListener('submit', async (e) => {
                 e.preventDefault();
                 const err = document.getElementById('login-err');
                 err.textContent = '';
                 const key = document.getElementById('admin-key').value;
                 const resp = await fetch('/api/admin/login', {
                   method: 'POST',
                   headers: { 'Content-Type': 'application/json' },
                   body: JSON.stringify({ key })
                 });
                 if (resp.ok) { location.reload(); return; }
                 const data = await resp.json().catch(() => ({}));
                 err.textContent = data.error || 'Chave inválida.';
               });
             </script>`
          : `<div class="topbar">
               <div class="brand">
                 <img src="/assets/zynk_icon.png" alt="Zynk" />
                 <div>
                   <h1>Zynk Music — Painel Privado</h1>
                   <small id="last-updated">Carregando métricas...</small>
                 </div>
               </div>
               <div class="actions">
                 <button id="refresh-btn" class="primary">Atualizar</button>
                 <button id="logout-btn">Sair</button>
               </div>
             </div>

             <div class="grid" id="kpi-grid"></div>

             <div class="cols">
               <div class="card">
                 <h2>Online por plataforma (últimos 5 min)</h2>
                 <div id="platform-breakdown" class="muted">Carregando...</div>
               </div>
               <div class="card">
                 <h2>Salas Zynk Jam ativas</h2>
                 <div id="jams-box" class="muted">Carregando...</div>
               </div>
             </div>

             <div class="cols">
               <div class="card">
                 <h2>Ouvindo recentemente</h2>
                 <div id="listening-box" class="muted">Carregando...</div>
               </div>
               <div class="card">
                 <h2>Downloads por versão (GitHub)</h2>
                 <div id="downloads-box" class="muted">Carregando...</div>
               </div>
             </div>

             <div class="cols">
               <div class="card">
                 <h2>Últimos acessos (app e web)</h2>
                 <div id="sessions-box" class="muted">Carregando...</div>
               </div>
               <div class="card">
                 <h2>Últimos feedbacks</h2>
                 <div id="feedbacks-box" class="muted">Carregando...</div>
               </div>
             </div>

             <script>
               const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
               const fmtTime = (iso) => iso ? new Date(iso).toLocaleString('pt-BR', { day:'2-digit', month:'2-digit', hour:'2-digit', minute:'2-digit' }) : '-';
               const platLabel = { windows:'Windows (PC)', android:'Android', ios:'iOS (.ipa)', app:'App (PC/Celular)', 'ios-web':'iPhone (Web)', 'web-app':'Web App', website:'Site Oficial', other:'Outro' };

               async function loadStats() {
                 const resp = await fetch('/api/admin/stats', { cache: 'no-store' });
                 if (resp.status === 401) { location.reload(); return; }
                 if (!resp.ok) return;
                 const d = await resp.json();
                 document.getElementById('last-updated').textContent = 'Atualizado em ' + fmtTime(d.generatedAt);

                 const kpis = [
                   { label: 'Online agora', val: d.onlineNow, sub: 'Últimos 5 min', live: true },
                   { label: 'Únicos (24h)', val: d.unique24h, sub: 'App + Web + Site' },
                   { label: 'Únicos (7 dias)', val: d.unique7d, sub: 'Total registrado: ' + d.uniqueTotal },
                   { label: 'Contas logadas', val: d.counts.profiles, sub: 'Backups: ' + d.counts.backups },
                   { label: 'Downloads totais', val: d.githubDownloads.total, sub: 'Win ' + d.githubDownloads.byPlatform.windows + ' • And ' + d.githubDownloads.byPlatform.android + ' • iOS ' + d.githubDownloads.byPlatform.ios },
                   { label: 'Criadores & Collab', val: d.counts.creatorTracks, sub: 'Playlists collab: ' + d.counts.collabPlaylists }
                 ];
                 document.getElementById('kpi-grid').innerHTML = kpis.map((k) => \`
                   <div class="card">
                     <div class="kpi-label">\${k.live ? '<span class="dot"></span>' : ''}\${esc(k.label)}</div>
                     <div class="kpi-val">\${esc(k.val)}</div>
                     <div class="kpi-sub">\${esc(k.sub)}</div>
                   </div>\`).join('');

                 const pb = d.onlineByPlatform || {};
                 const platRows = Object.entries(pb).filter(([,v]) => v > 0);
                 document.getElementById('platform-breakdown').innerHTML = platRows.length === 0
                   ? '<p class="muted">Nenhum dispositivo ativo nos últimos 5 minutos.</p>'
                   : '<table><thead><tr><th>Plataforma</th><th>Online</th></tr></thead><tbody>' +
                     platRows.map(([k, v]) => \`<tr><td>\${esc(platLabel[k] || k)}</td><td><strong>\${v}</strong></td></tr>\`).join('') +
                     '</tbody></table>';

                 document.getElementById('jams-box').innerHTML = !d.activeJams || d.activeJams.length === 0
                   ? '<p class="muted">Nenhuma sala Zynk Jam ativa agora.</p>'
                   : d.activeJams.map((j) => \`
                       <div class="list-item">
                         <span class="pill live">\${esc(j.code)}</span>
                         <strong>\${esc(j.hostName)}</strong> (\${j.membersCount} na sala)
                         <div class="muted">\${j.trackTitle ? esc(j.trackTitle) + ' — ' + esc(j.trackArtist || '') : 'Sem música tocando'}</div>
                       </div>\`).join('');

                 document.getElementById('listening-box').innerHTML = !d.listeningNow || d.listeningNow.length === 0
                   ? '<p class="muted">Nenhuma atividade recente de reprodução.</p>'
                   : d.listeningNow.map((a) => \`
                       <div class="list-item">
                         <strong>\${esc(a.displayName)}</strong>
                         <span class="muted">• \${fmtTime(a.updatedAt)}</span>
                         <div class="muted">\${esc(a.trackTitle || '')} \${a.trackArtist ? '— ' + esc(a.trackArtist) : ''}</div>
                       </div>\`).join('');

                 const rels = d.githubDownloads.releases || [];
                 document.getElementById('downloads-box').innerHTML = rels.length === 0
                   ? (d.githubDownloads.rateLimited
                       ? '<p class="muted">Limite temporário da API pública do GitHub no IP do Render. Atualize em alguns minutos (ou adicione um GITHUB_TOKEN no Render para 5.000 req/h).</p>'
                       : '<p class="muted">Sem dados de releases.</p>')
                   : '<table><thead><tr><th>Versão</th><th>Win</th><th>And</th><th>iOS</th><th>Total</th></tr></thead><tbody>' +
                     rels.map((r) => \`<tr><td><strong>\${esc(r.tag)}</strong></td><td>\${r.windows}</td><td>\${r.android}</td><td>\${r.ios}</td><td><strong>\${r.total}</strong></td></tr>\`).join('') +
                     '</tbody></table>';

                 document.getElementById('sessions-box').innerHTML = !d.recentSessions || d.recentSessions.length === 0
                   ? '<p class="muted">Nenhum acesso registrado ainda após esta atualização.</p>'
                   : '<table><thead><tr><th>Usuário</th><th>Plataforma</th><th>Versão</th><th>Visto em</th></tr></thead><tbody>' +
                     d.recentSessions.map((s) => \`<tr><td>\${s.isOnline ? '<span class="dot"></span>' : ''}\${esc(s.displayName)}</td><td>\${esc(platLabel[s.platform] || s.platform)}</td><td>\${esc(s.appVersion || '-')}</td><td>\${fmtTime(s.lastSeenAt)}</td></tr>\`).join('') +
                     '</tbody></table>';

                 document.getElementById('feedbacks-box').innerHTML = !d.recentFeedbacks || d.recentFeedbacks.length === 0
                   ? '<p class="muted">Nenhum feedback enviado.</p>'
                   : d.recentFeedbacks.map((f) => \`
                       <div class="list-item">
                         <span class="pill">\${esc(f.category || 'Feedback')}</span>
                         <strong>\${esc(f.user_name || 'Anônimo')}</strong>
                         <span class="muted">(\${esc(f.platform || '-')}) • \${fmtTime(f.created_at)}</span>
                         <div style="margin-top:4px">\${esc(f.message)}</div>
                       </div>\`).join('');
               }

               document.getElementById('refresh-btn').addEventListener('click', loadStats);
               document.getElementById('logout-btn').addEventListener('click', async () => {
                 await fetch('/api/admin/logout', { method: 'POST' });
                 location.reload();
               });
               loadStats();
               setInterval(loadStats, 30000);
             </script>`
    }
  </div>
</body>
</html>`;
}
