import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: cors });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (!["GET", "POST"].includes(req.method)) return reply({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!url || !serviceKey || !token) return reply({ error: "authentication_required" }, 401);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) return reply({ error: "invalid_session" }, 401);

  if (req.method === "POST") {
    let body: any;
    try { body = await req.json(); } catch { return reply({ error: "invalid_json" }, 400); }
    const allowed = ["playback_started", "playback_progress", "playback_paused", "playback_completed", "playback_error"];
    const mediaTypes = ["movie", "series", "episode", "live"];
    if (!allowed.includes(body?.eventType) ||
        !mediaTypes.includes(body?.mediaType) ||
        typeof body?.contentId !== "string" || body.contentId.length < 1 || body.contentId.length > 180 ||
        typeof body?.contentTitle !== "string" || body.contentTitle.trim().length < 1 || body.contentTitle.length > 240 ||
        typeof body?.sessionId !== "string" || !/^[0-9a-f-]{36}$/i.test(body.sessionId)) {
      return reply({ error: "invalid_event" }, 400);
    }
    const position = Number(body.positionSeconds ?? 0);
    const duration = body.durationSeconds == null ? null : Number(body.durationSeconds);
    if (!Number.isInteger(position) || position < 0 || position > 604800 ||
        (duration !== null && (!Number.isInteger(duration) || duration < 0 || duration > 604800))) {
      return reply({ error: "invalid_position" }, 400);
    }
    const { error } = await admin.from("viewer_playback_events").insert({
      user_id: user.id,
      session_id: body.sessionId,
      event_type: body.eventType,
      content_id: body.contentId,
      content_title: body.contentTitle.trim(),
      media_type: body.mediaType,
      position_seconds: position,
      duration_seconds: duration,
    });
    if (error) return reply({ error: "event_storage_failed" }, 502);
    return reply({ recorded: true });
  }

  const { data: adminRecord, error: adminError } = await admin
    .from("viewer_admins").select("email")
    .eq("email", (user.email || "").toLowerCase()).maybeSingle();
  if (adminError || !adminRecord) return reply({ error: "admin_access_required" }, 403);

  const since = new Date(Date.now() - 30 * 86400000).toISOString();
  const { data: events, error } = await admin.from("viewer_playback_events")
    .select("user_id,session_id,event_type,content_id,content_title,media_type,position_seconds,duration_seconds,occurred_at")
    .gte("occurred_at", since).order("occurred_at", { ascending: false }).limit(20000);
  if (error) return reply({ error: "analytics_unavailable" }, 502);

  const sessions = new Map<string, any>();
  const activeUsers = new Set<string>();
  const titles = new Map<string, any>();
  let starts = 0, completions = 0, errors = 0;
  for (const event of events || []) {
    activeUsers.add(event.user_id);
    if (event.event_type === "playback_started") starts++;
    if (event.event_type === "playback_completed") completions++;
    if (event.event_type === "playback_error") errors++;
    const key = event.session_id;
    const current = sessions.get(key) || {
      userId: event.user_id, contentId: event.content_id, title: event.content_title,
      mediaType: event.media_type, maxPosition: 0, duration: event.duration_seconds || 0,
      started: false, completed: false, lastAt: event.occurred_at,
    };
    current.maxPosition = Math.max(current.maxPosition, event.position_seconds || 0);
    current.duration = Math.max(current.duration, event.duration_seconds || 0);
    current.started ||= event.event_type === "playback_started";
    current.completed ||= event.event_type === "playback_completed";
    if (Date.parse(event.occurred_at) > Date.parse(current.lastAt)) current.lastAt = event.occurred_at;
    sessions.set(key, current);
  }
  let totalWatchedSeconds = 0;
  for (const session of sessions.values()) {
    totalWatchedSeconds += Math.min(session.maxPosition, session.duration || session.maxPosition);
    const key = session.contentId;
    const item = titles.get(key) || { contentId: key, title: session.title, mediaType: session.mediaType, views: 0, watchedSeconds: 0, completions: 0 };
    if (session.started) item.views++;
    if (session.completed) item.completions++;
    item.watchedSeconds += Math.min(session.maxPosition, session.duration || session.maxPosition);
    titles.set(key, item);
  }
  const popular = [...titles.values()].sort((a, b) => b.views - a.views || b.watchedSeconds - a.watchedSeconds).slice(0, 20);
  return reply({
    periodDays: 30,
    totals: {
      playbackStarts: starts,
      completed: completions,
      playbackErrors: errors,
      uniqueViewers: activeUsers.size,
      viewingHours: Math.round(totalWatchedSeconds / 360) / 10,
      sessions: sessions.size,
    },
    popular,
    generatedAt: new Date().toISOString(),
    truncated: (events || []).length >= 20000,
  });
});