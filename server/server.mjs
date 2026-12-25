import http from "node:http";
import { WebSocketServer } from "ws";

const PORT = Number(process.env.PORT || 8765);
const HOST = "0.0.0.0";
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const ROOM_IDLE_TTL_MS = 30 * 60 * 1000;
const CLEANUP_INTERVAL_MS = 60 * 1000;
const RELAY_TYPES = new Set([
  "sel",
  "start",
  "rr",
  "i",
  "cs",
  "rematch",
  "back_select",
]);

/** @type {Map<string, { host: any, guest: any, lastActive: number }>} */
const rooms = new Map();

function generateCode() {
  for (let attempt = 0; attempt < 32; attempt++) {
    let code = "";
    for (let i = 0; i < 4; i++) {
      const idx = Math.floor(Math.random() * CODE_ALPHABET.length);
      code += CODE_ALPHABET[idx];
    }
    if (!rooms.has(code)) {
      return code;
    }
  }
  return String(Date.now()).slice(-4);
}

function sendJson(ws, obj) {
  if (ws && ws.readyState === 1) {
    ws.send(JSON.stringify(obj));
  }
}

function removeFromRoom(ws) {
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
    // Host left: clear guest association and delete room cleanly.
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
  if (req.method === "OPTIONS") {
    res.writeHead(204);
    res.end();
    return;
  }
  if (req.url === "/" || req.url === "/health" || req.url?.startsWith("/health?")) {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size }));
    return;
  }
  res.writeHead(404, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ ok: false, error: "not_found" }));
});

const wss = new WebSocketServer({ server });

wss.on("connection", (ws) => {
  ws._roomCode = null;
  ws._slot = -1;

  ws.on("message", (data) => {
    const raw = typeof data === "string" ? data : data.toString("utf8");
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
      const code = generateCode();
      rooms.set(code, { host: ws, guest: null, lastActive: Date.now() });
      ws._roomCode = code;
      ws._slot = 0;
      sendJson(ws, { t: "created", code, slot: 0 });
      return;
    }

    if (msg.t === "join") {
      const code = String(msg.code || "").trim().toUpperCase();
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
      room.lastActive = Date.now();
      ws._roomCode = code;
      ws._slot = 1;
      sendJson(ws, { t: "joined", code, slot: 1 });
      if (room.host && room.host.readyState === 1) {
        sendJson(room.host, { t: "peer_joined", code });
      }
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
      room.lastActive = Date.now();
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
