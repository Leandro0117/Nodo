import { WebSocketServer, WebSocket } from "ws";
import { authenticateToken, bearerToken } from "../utils/auth.js";
import { getChatAccess, saveChatMessage } from "../services/chatAccess.js";

// Códigos de cierre propios (4000-4999). La app no reintenta la conexión
// cuando recibe uno de estos, porque reintentar no lo arreglaría.
export const WS_CLOSE = {
  BAD_REQUEST: 4400,
  SESSION_INVALID: 4401,
  FORBIDDEN: 4403,
  NOT_FOUND: 4404,
};

const HEARTBEAT_MS = 30_000;

// conversationId -> Set<WebSocket>
const rooms = new Map();

function broadcast(conversationId, payload) {
  const room = rooms.get(conversationId);
  if (!room) return;
  for (const client of room) {
    if (client.readyState === WebSocket.OPEN) client.send(payload);
  }
}

function sendError(ws, message) {
  if (ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify({ type: "error", message }));
  }
}

/**
 * Chat en tiempo real: ws(s)://<host>/chat?conversationId=<id>
 * con el header "Authorization: Bearer <token>", el mismo de la API.
 *
 * Solo pueden conectarse las dos partes de la postulación. El remitente de
 * cada mensaje es siempre el usuario de la sesión, nunca uno que mande la app.
 * Sesión y permisos se revisan otra vez en cada mensaje, así que cerrar
 * sesión o que se cierre el trabajo corta la escritura de inmediato.
 */
export function setupChatWebSocket(httpServer) {
  const wss = new WebSocketServer({ server: httpServer, path: "/chat", maxPayload: 16 * 1024 });

  wss.on("connection", (ws, req) => {
    const params = new URL(req.url ?? "", "http://localhost").searchParams;
    const conversationId = params.get("conversationId");
    const token = bearerToken(req.headers);

    // Los mensajes que lleguen mientras se valida la conexión esperan aquí.
    const ready = authorizeConnection(ws, token, conversationId);

    ws.isAlive = true;
    ws.on("pong", () => { ws.isAlive = true; });

    ws.on("message", async (raw) => {
      if (!(await ready)) return;

      let content;
      try {
        ({ content } = JSON.parse(raw.toString()));
      } catch {
        return sendError(ws, "Mensaje inválido.");
      }

      try {
        const { user, error: authError } = await authenticateToken(token);
        if (authError) {
          return ws.close(authError.status === 401 ? WS_CLOSE.SESSION_INVALID : WS_CLOSE.FORBIDDEN, authError.body.code);
        }

        const access = await getChatAccess(user.id, { conversationId });
        if (access.error) return ws.close(WS_CLOSE.FORBIDDEN, "forbidden");
        if (!access.canWrite) return sendError(ws, "Este chat ya está cerrado.");

        const { message, error } = await saveChatMessage(conversationId, user.id, content);
        if (error) return sendError(ws, error.message);

        broadcast(conversationId, JSON.stringify({ type: "message", ...message }));
      } catch (e) {
        console.error("WS: error saving message:", e);
        sendError(ws, "No se pudo enviar el mensaje.");
      }
    });

    ws.on("close", () => {
      const room = rooms.get(conversationId);
      if (room) {
        room.delete(ws);
        if (room.size === 0) rooms.delete(conversationId);
      }
    });

    ws.on("error", (err) => console.error("WS client error:", err.message));
  });

  // Corta las conexiones muertas (el celular perdió la red sin cerrar) y
  // mantiene vivas las demás frente a proxies que cierran conexiones inactivas.
  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) {
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      ws.ping();
    }
  }, HEARTBEAT_MS);
  wss.on("close", () => clearInterval(heartbeat));
}

/** Valida sesión y permisos; si todo está bien, une el socket a la sala. */
async function authorizeConnection(ws, token, conversationId) {
  try {
    if (!conversationId) {
      ws.close(WS_CLOSE.BAD_REQUEST, "conversationId required");
      return false;
    }

    const { user, error } = await authenticateToken(token);
    if (error) {
      ws.close(error.status === 401 ? WS_CLOSE.SESSION_INVALID : WS_CLOSE.FORBIDDEN, error.body.code);
      return false;
    }

    const access = await getChatAccess(user.id, { conversationId });
    if (access.error) {
      ws.close(access.error.status === 404 ? WS_CLOSE.NOT_FOUND : WS_CLOSE.FORBIDDEN, "forbidden");
      return false;
    }

    if (ws.readyState !== WebSocket.OPEN) return false;
    if (!rooms.has(conversationId)) rooms.set(conversationId, new Set());
    rooms.get(conversationId).add(ws);
    return true;
  } catch (e) {
    console.error("WS: error authorizing connection:", e);
    ws.close(1011, "internal error");
    return false;
  }
}
