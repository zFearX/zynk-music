import crypto from 'node:crypto';

export function createNotificationsModule({
  supabaseUrl,
  supabaseAnonKey,
  readJsonBody,
  sendJson,
}) {
  const byUser = new Map(); // userId -> Array<Notification>
  const loadedUsers = new Set();

  function mapDbRow(r) {
    return {
      id: String(r.id),
      recipientId: String(r.recipient_id || ''),
      type: String(r.type || 'info'),
      actorId: r.actor_id ? String(r.actor_id) : null,
      actorName: String(r.actor_name || 'Zynk Music'),
      actorPhotoUrl: r.actor_photo_url ? String(r.actor_photo_url) : null,
      title: String(r.title || 'Notificação'),
      body: String(r.body || ''),
      targetRoute: r.target_route ? String(r.target_route) : null,
      isRead: Boolean(r.is_read),
      createdAt: r.created_at || new Date().toISOString(),
    };
  }

  async function ensureUserLoaded(userId) {
    if (!userId || loadedUsers.has(userId)) return;
    loadedUsers.add(userId);
    if (!supabaseUrl || !supabaseAnonKey) return;
    try {
      const q = new URL(`${supabaseUrl}/rest/v1/zynk_notifications`);
      q.searchParams.set('select', '*');
      q.searchParams.set('recipient_id', `eq.${userId}`);
      q.searchParams.set('order', 'created_at.desc');
      q.searchParams.set('limit', '60');
      const resp = await fetch(q, {
        headers: {
          apikey: supabaseAnonKey,
          Authorization: `Bearer ${supabaseAnonKey}`,
        },
      });
      if (!resp.ok) return;
      const rows = await resp.json();
      if (Array.isArray(rows)) {
        const existing = byUser.get(userId) || [];
        const merged = new Map();
        for (const r of rows) {
          const item = mapDbRow(r);
          merged.set(item.id, item);
        }
        for (const item of existing) {
          merged.set(item.id, item);
        }
        const sorted = [...merged.values()]
          .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
          .slice(0, 60);
        byUser.set(userId, sorted);
      }
    } catch (_) {}
  }

  async function createNotification({
    recipientId,
    type = 'info',
    actorId = null,
    actorName = 'Zynk Music',
    actorPhotoUrl = null,
    title = 'Notificação',
    body = '',
    targetRoute = null,
  }) {
    const cleanRecipient = String(recipientId || '').trim();
    const cleanActor = actorId ? String(actorId).trim() : null;
    if (!cleanRecipient) return null;
    if (cleanActor && cleanActor === cleanRecipient) return null;

    await ensureUserLoaded(cleanRecipient);
    const list = byUser.get(cleanRecipient) || [];

    // Avoid duplicate spam within 30 seconds for the exact same type + actor + body
    const nowMs = Date.now();
    const dup = list.find(
      (n) =>
        n.type === type &&
        n.actorId === cleanActor &&
        n.body === body &&
        nowMs - (Date.parse(n.createdAt) || 0) < 30000,
    );
    if (dup) return dup;

    const item = {
      id: `ntf_${Date.now()}_${crypto.randomBytes(4).toString('hex')}`,
      recipientId: cleanRecipient,
      type: String(type),
      actorId: cleanActor,
      actorName: String(actorName || 'Ouvinte').trim().slice(0, 60),
      actorPhotoUrl: actorPhotoUrl ? String(actorPhotoUrl).trim() : null,
      title: String(title || 'Notificação').trim().slice(0, 80),
      body: String(body || '').trim().slice(0, 220),
      targetRoute: targetRoute ? String(targetRoute).trim() : null,
      isRead: false,
      createdAt: new Date(nowMs).toISOString(),
    };

    const next = [item, ...list].slice(0, 60);
    byUser.set(cleanRecipient, next);

    if (supabaseUrl && supabaseAnonKey) {
      fetch(`${supabaseUrl}/rest/v1/zynk_notifications`, {
        method: 'POST',
        headers: {
          apikey: supabaseAnonKey,
          Authorization: `Bearer ${supabaseAnonKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          id: item.id,
          recipient_id: item.recipientId,
          type: item.type,
          actor_id: item.actorId,
          actor_name: item.actorName,
          actor_photo_url: item.actorPhotoUrl,
          title: item.title,
          body: item.body,
          target_route: item.targetRoute,
          is_read: false,
          created_at: item.createdAt,
        }),
      }).catch(() => {});
    }
    return item;
  }

  function unreadCountFor(userId) {
    const list = byUser.get(userId) || [];
    return list.reduce((acc, n) => acc + (n.isRead ? 0 : 1), 0);
  }

  async function handleRequest(req, res, url) {
    if (url.pathname === '/api/notifications' && req.method === 'GET') {
      const userId = (url.searchParams.get('userId') || '').trim();
      if (!userId) {
        sendJson(res, 200, { notifications: [], unreadCount: 0 });
        return true;
      }
      await ensureUserLoaded(userId);
      const notifications = byUser.get(userId) || [];
      sendJson(res, 200, {
        notifications,
        unreadCount: unreadCountFor(userId),
      });
      return true;
    }

    if (url.pathname === '/api/notifications/read' && req.method === 'POST') {
      const body = await readJsonBody(req);
      const userId = String(body.userId || '').trim();
      const id = body.id ? String(body.id).trim() : null;
      if (!userId) {
        sendJson(res, 400, { error: 'userId obrigatório.' });
        return true;
      }
      await ensureUserLoaded(userId);
      const list = byUser.get(userId) || [];
      for (const n of list) {
        if (!id || n.id === id) {
          n.isRead = true;
        }
      }
      if (supabaseUrl && supabaseAnonKey) {
        try {
          const patchUrl = new URL(`${supabaseUrl}/rest/v1/zynk_notifications`);
          patchUrl.searchParams.set('recipient_id', `eq.${userId}`);
          if (id) patchUrl.searchParams.set('id', `eq.${id}`);
          await fetch(patchUrl, {
            method: 'PATCH',
            headers: {
              apikey: supabaseAnonKey,
              Authorization: `Bearer ${supabaseAnonKey}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({ is_read: true }),
          });
        } catch (_) {}
      }
      sendJson(res, 200, { ok: true, unreadCount: unreadCountFor(userId) });
      return true;
    }

    if (url.pathname === '/api/notifications' && req.method === 'DELETE') {
      const userId = (url.searchParams.get('userId') || '').trim();
      const id = (url.searchParams.get('id') || '').trim();
      if (!userId) {
        sendJson(res, 400, { error: 'userId obrigatório.' });
        return true;
      }
      await ensureUserLoaded(userId);
      const list = byUser.get(userId) || [];
      if (id) {
        byUser.set(userId, list.filter((n) => n.id !== id));
      } else {
        byUser.set(userId, []);
      }
      if (supabaseUrl && supabaseAnonKey) {
        try {
          const delUrl = new URL(`${supabaseUrl}/rest/v1/zynk_notifications`);
          delUrl.searchParams.set('recipient_id', `eq.${userId}`);
          if (id) delUrl.searchParams.set('id', `eq.${id}`);
          await fetch(delUrl, {
            method: 'DELETE',
            headers: {
              apikey: supabaseAnonKey,
              Authorization: `Bearer ${supabaseAnonKey}`,
            },
          });
        } catch (_) {}
      }
      sendJson(res, 200, { ok: true, unreadCount: unreadCountFor(userId) });
      return true;
    }

    return false;
  }

  return { createNotification, handleRequest };
}
