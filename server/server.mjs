/**
 * Octo Battle 1v1 WebSocket Room Relay Server
 *
 * Lightweight room-code signaling and 60Hz packed-input relay designed for
 * Render Free Tier and local development. Performs zero game simulation.
 *
 * HTTP Endpoints:
 *   GET / and GET /health -> 200 JSON { ok: true, rooms: <count> }
 *
 * WebSocket Protocol (JSON text frames):
 *   Client -> Server:
 *     { t: "create" }                     Create a 4-char room (host, slot 0).
 *     { t: "join", code: "ABCD" }         Join an existing room (guest, slot 1).
 *     { t: "ping", ts: <ms> }             Latency echo; replies { t: "pong", ts }.
 *     { t: "sel"|"start"|"rr"|"i"|"cs"|"rematch"|"back_select", ... }
 *                                         Relayed verbatim to the other peer.
 *
 * Security & Resource Controls:
 *   - maxPayload: 12288 bytes per WebSocket frame (OOM DoS protection).
 *   - MAX_RELAY_BYTES: 8192 bytes per relayed message payload.
 *   - MAX_ROOMS: 500 concurrent rooms.
 *   - MAX_CONNECTIONS: 1000 concurrent WebSocket connections.
 *   - MAX_QUICKMATCH_QUEUE: 200 waiting Quickmatch sockets.
 *   - Per-socket sliding-window rate limit (240 messages/second by default).
 *   - Strict URL-parsed Origin allow-list via ALLOWED_ORIGINS env var (empty Origin allowed for native clients).
 *   - Strict 4-char room code regex validation and prototype-key rejection.
 *   - 30-second ping/pong heartbeat to reap half-open mobile connections.
 *
 * Additional Client -> Server Messages:
 *   { t: "qm_join" } / { t: "qm_cancel" }   Quickmatch queue join / leave.
 *   { t: "rtc_offer"|"rtc_answer"|"rtc_ice"|"p2p_ping"|"p2p_pong", ... }
 *                                           WebRTC signaling relayed verbatim.
 *
 * Additional Server -> Client Messages:
 *   { t: "ice_config", iceServers: [...] }  Optional TURN config sent on connect.
 */
import http from "node:http";
import { WebSocketServer } from "ws";

const PORT = Number(process.env.PORT || 8765);
const HOST = "0.0.0.0";
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CODE_RE = /^[A-Z2-9]{4}$/;
const ROOM_IDLE_TTL_MS = 30 * 60 * 1000;
const CLEANUP_INTERVAL_MS = 60 * 1000;
const HEARTBEAT_INTERVAL_MS = 30 * 1000;
const MAX_PAYLOAD_BYTES = 12288;
const MAX_RELAY_BYTES = 8192;
const MAX_ROOMS = 500;
const MAX_CONNECTIONS = 1000;
const MAX_QUICKMATCH_QUEUE = 200;
const RATE_LIMIT_PER_SEC = Number(process.env.RATE_LIMIT_PER_SEC || 240);
const FORBIDDEN_KEYS = ['"__proto__"', '"constructor"', '"prototype"'];
const RELAY_TYPES = new Set([
  "sel",
  "start",
  "rr",
  "i",
  "cs",
  "rematch",
  "back_select",
  "rtc_offer",
  "rtc_answer",
  "rtc_ice",
  "p2p_ping",
  "p2p_pong",
]);

const DEFAULT_ALLOWED_ORIGINS = [
  "https://torvexen.github.io",
  "http://localhost",
  "http://127.0.0.1",
];

const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS || "")
  .split(",")
  .map((s) => s.trim())
  .filter(Boolean);
const EFFECTIVE_ORIGINS =
  ALLOWED_ORIGINS.length > 0 ? ALLOWED_ORIGINS : DEFAULT_ALLOWED_ORIGINS;

const TURN_URLS = (process.env.TURN_URLS || "")
  .split(",")
  .map((s) => s.trim())
  .filter(Boolean);
const TURN_USERNAME = String(process.env.TURN_USERNAME || "").trim();
const TURN_CREDENTIAL = String(process.env.TURN_CREDENTIAL || "").trim();
const EXTRA_ICE_SERVERS =
  TURN_URLS.length > 0
    ? [
        {
          urls: TURN_URLS.length === 1 ? TURN_URLS[0] : TURN_URLS,
          ...(TURN_USERNAME ? { username: TURN_USERNAME } : {}),
          ...(TURN_CREDENTIAL ? { credential: TURN_CREDENTIAL } : {}),
        },
      ]
    : [];

/** @type {Map<string, { host: any, guest: any, lastActive: number }>} */
const rooms = new Map();
/** @type {Array<any>} */
const quickmatchQueue = [];

function removeFromQuickmatch(ws) {
  const idx = quickmatchQueue.indexOf(ws);
  if (idx >= 0) {
    quickmatchQueue.splice(idx, 1);
  }
}

function isOriginAllowed(originHeader) {
  if (!originHeader || originHeader === "null") {
    return true;
  }
  let parsed;
  try {
    parsed = new URL(String(originHeader));
  } catch {
    return false;
  }
  if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
    return false;
  }
  return EFFECTIVE_ORIGINS.some((allowed) => {
    let allowedUrl;
    try {
      allowedUrl = new URL(allowed);
    } catch {
      return false;
    }
    if (parsed.protocol !== allowedUrl.protocol) {
      return false;
    }
    if (parsed.hostname.toLowerCase() !== allowedUrl.hostname.toLowerCase()) {
      return false;
    }
    // Allow any port when the allow-list entry omits an explicit port (e.g., http://localhost).
    if (allowedUrl.port && parsed.port !== allowedUrl.port) {
      return false;
    }
    return true;
  });
}

function hasForbiddenKey(raw) {
  for (let i = 0; i < FORBIDDEN_KEYS.length; i++) {
    if (raw.includes(FORBIDDEN_KEYS[i])) {
      return true;
    }
  }
  return false;
}

function generateCode() {
  for (let attempt = 0; attempt < 64; attempt++) {
    let code = "";
    for (let i = 0; i < 4; i++) {
      const idx = Math.floor(Math.random() * CODE_ALPHABET.length);
      code += CODE_ALPHABET[idx];
    }
    if (!rooms.has(code)) {
      return code;
    }
  }
  return null;
}

function sendJson(ws, obj) {
  if (ws && ws.readyState === 1) {
    ws.send(JSON.stringify(obj));
  }
}

function removeFromRoom(ws) {
  removeFromQuickmatch(ws);
  const code = ws._roomCode;
  if (!code) {
    return;
  }
  ws._roomCode = null;
  ws._slot = -1;
  const room = rooms.get(code);
  if (!room) {
    return;
  }
  const other = room.host === ws ? room.guest : room.host;
  if (room.host === ws) {
    room.host = null;
  }
  if (room.guest === ws) {
    room.guest = null;
  }
  if (other && other.readyState === 1) {
    sendJson(other, { t: "peer_left", code });
  }
  if (!room.host && !room.guest) {
    rooms.delete(code);
  } else if (!room.host) {
    if (room.guest) {
      room.guest._roomCode = null;
      room.guest._slot = -1;
    }
    rooms.delete(code);
  }
}

const server = http.createServer((req, res) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "GET, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("Cache-Control", "no-store");
  if (req.method === "OPTIONS") {
    res.writeHead(204);
    res.end();
    return;
  }
  if (
    req.url === "/" ||
    req.url === "/health" ||
    req.url?.startsWith("/health?")
  ) {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(
      JSON.stringify({
        ok: true,
        rooms: rooms.size,
        queue: quickmatchQueue.length,
      }),
    );
    return;
  }
  res.writeHead(404, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ ok: false, error: "not_found" }));
});

server.on("connection", (socket) => {
  socket.setNoDelay(true);
});

const wss = new WebSocketServer({
  server,
  maxPayload: MAX_PAYLOAD_BYTES,
  perMessageDeflate: false,
});

wss.on("connection", (ws, req) => {
  if (wss.clients.size > MAX_CONNECTIONS) {
    ws.close(1013, "server_busy");
    return;
  }
  if (!isOriginAllowed(req?.headers?.origin)) {
    ws.close(1008, "origin_not_allowed");
    return;
  }

  ws._roomCode = null;
  ws._slot = -1;
  ws._alive = true;
  ws._rateWinStart = Date.now();
  ws._rateCount = 0;

  if (EXTRA_ICE_SERVERS.length > 0) {
    sendJson(ws, { t: "ice_config", iceServers: EXTRA_ICE_SERVERS });
  }

  ws.on("pong", () => {
    ws._alive = true;
  });

  ws.on("message", (data) => {
    const now = Date.now();
    if (now - ws._rateWinStart >= 1000) {
      ws._rateWinStart = now;
      ws._rateCount = 1;
    } else {
      ws._rateCount += 1;
      if (ws._rateCount > RATE_LIMIT_PER_SEC) {
        ws.close(1008, "rate_limit");
        return;
      }
    }

    const raw = typeof data === "string" ? data : data.toString("utf8");
    if (raw.length > MAX_RELAY_BYTES || hasForbiddenKey(raw)) {
      return;
    }

    let msg;
    try {
      msg = JSON.parse(raw);
    } catch {
      return;
    }
    if (!msg || typeof msg.t !== "string") {
      return;
    }

    if (msg.t === "ping") {
      sendJson(ws, { t: "pong", ts: msg.ts });
      return;
    }

    if (msg.t === "create") {
      removeFromRoom(ws);
      if (rooms.size >= MAX_ROOMS) {
        sendJson(ws, { t: "error", reason: "server_full" });
        return;
      }
      const code = generateCode();
      if (!code) {
        sendJson(ws, { t: "error", reason: "server_full" });
        return;
      }
      rooms.set(code, { host: ws, guest: null, lastActive: now });
      ws._roomCode = code;
      ws._slot = 0;
      sendJson(ws, { t: "created", code, slot: 0 });
      return;
    }

    if (msg.t === "join") {
      const code = String(msg.code || "").trim().toUpperCase();
      if (!CODE_RE.test(code)) {
        sendJson(ws, { t: "error", reason: "not_found" });
        return;
      }
      const room = rooms.get(code);
      if (!room) {
        sendJson(ws, { t: "error", reason: "not_found" });
        return;
      }
      if (room.guest && room.guest !== ws) {
        sendJson(ws, { t: "error", reason: "full" });
        return;
      }
      removeFromRoom(ws);
      room.guest = ws;
      room.lastActive = now;
      ws._roomCode = code;
      ws._slot = 1;
      sendJson(ws, { t: "joined", code, slot: 1 });
      if (room.host && room.host.readyState === 1) {
        sendJson(room.host, { t: "peer_joined", code });
      }
      return;
    }

    if (msg.t === "qm_cancel") {
      removeFromQuickmatch(ws);
      sendJson(ws, { t: "qm_cancelled" });
      return;
    }

    if (msg.t === "qm_join") {
      removeFromRoom(ws);
      while (quickmatchQueue.length > 0 && quickmatchQueue[0].readyState !== 1) {
        quickmatchQueue.shift();
      }
      if (quickmatchQueue.length > 0) {
        const waiter = quickmatchQueue.shift();
        if (rooms.size >= MAX_ROOMS) {
          quickmatchQueue.unshift(waiter);
          sendJson(ws, { t: "error", reason: "server_full" });
          return;
        }
        const code = generateCode();
        if (!code) {
          quickmatchQueue.unshift(waiter);
          sendJson(ws, { t: "error", reason: "server_full" });
          return;
        }
        rooms.set(code, { host: waiter, guest: ws, lastActive: now });
        waiter._roomCode = code;
        waiter._slot = 0;
        ws._roomCode = code;
        ws._slot = 1;
        sendJson(waiter, { t: "qm_matched", code, slot: 0 });
        sendJson(ws, { t: "qm_matched", code, slot: 1 });
        return;
      }
      if (quickmatchQueue.length >= MAX_QUICKMATCH_QUEUE) {
        sendJson(ws, { t: "error", reason: "queue_full" });
        return;
      }
      quickmatchQueue.push(ws);
      sendJson(ws, { t: "qm_queued", waiting: quickmatchQueue.length });
      return;
    }

    if (RELAY_TYPES.has(msg.t)) {
      const code = ws._roomCode;
      if (!code) {
        return;
      }
      const room = rooms.get(code);
      if (!room) {
        return;
      }
      room.lastActive = now;
      const other = room.host === ws ? room.guest : room.host;
      if (other && other.readyState === 1) {
        other.send(raw);
      }
    }
  });

  ws.on("close", () => {
    removeFromRoom(ws);
  });

  ws.on("error", () => {
    removeFromRoom(ws);
  });
});

const heartbeatTimer = setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws._alive) {
      removeFromRoom(ws);
      ws.terminate();
      continue;
    }
    ws._alive = false;
    ws.ping();
  }
}, HEARTBEAT_INTERVAL_MS);
heartbeatTimer.unref?.();

const cleanupTimer = setInterval(() => {
  const now = Date.now();
  for (const [code, room] of rooms.entries()) {
    if (now - room.lastActive > ROOM_IDLE_TTL_MS) {
      if (room.host && room.host.readyState <= 1) {
        room.host.close();
      }
      if (room.guest && room.guest.readyState <= 1) {
        room.guest.close();
      }
      rooms.delete(code);
    }
  }
}, CLEANUP_INTERVAL_MS);
cleanupTimer.unref?.();

server.listen(PORT, HOST, () => {
  console.log(`Octo Battle relay listening on http://${HOST}:${PORT}`);
});
