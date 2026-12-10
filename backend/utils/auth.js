import jwt from "jsonwebtoken";
import { prisma } from "../database/prisma.js";

// Sin secreto no hay forma segura de firmar sesiones: mejor no arrancar que
// arrancar con uno inventado que cualquiera podría adivinar.
const SECRET = process.env.JWT_SECRET;
if (!SECRET || SECRET.length < 32) {
  throw new Error(
    "Falta JWT_SECRET (mínimo 32 caracteres). Genera uno con: " +
    "node -e \"console.log(require('crypto').randomBytes(48).toString('base64'))\""
  );
}

const EXPIRES_IN = process.env.JWT_EXPIRES_IN || "30d";

/**
 * Token de sesión que la app manda en cada petición como
 * "Authorization: Bearer <token>". Lleva el id del usuario (sub) y su
 * tokenVersion (ver): si la versión cambia, el token deja de servir.
 */
export function signSessionToken(user) {
  return jwt.sign({ ver: user.tokenVersion ?? 0 }, SECRET, {
    subject: user.id,
    expiresIn: EXPIRES_IN,
  });
}

/**
 * Exige una sesión válida de una cuenta activa. Deja el usuario en req.user
 * ({ id, isWorker }) para que las rutas decidan con él, nunca con un id que
 * venga en el body o en la URL.
 *
 * 401 SESSION_INVALID  = no hay sesión o ya no sirve.
 * 403 ACCOUNT_INACTIVE = la sesión es válida pero la cuenta no está activa.
 * Con cualquiera de los dos códigos la app cierra la sesión y vuelve al login;
 * otros 401/403 (contraseña incorrecta, sin permiso) no la cierran.
 */
/**
 * Valida un token de sesión. Devuelve { user: { id, isWorker } } o
 * { error: { status, body } } con la respuesta que corresponde. Lo usan
 * requireAuth (HTTP) y el WebSocket del chat.
 */
export async function authenticateToken(token) {
  const invalid = {
    error: { status: 401, body: { message: "Invalid or expired session.", code: "SESSION_INVALID" } },
  };
  if (!token) return invalid;

  let payload;
  try {
    payload = jwt.verify(token, SECRET);
  } catch {
    return invalid;
  }

  const user = await prisma.appUser.findUnique({
    where: { id: payload.sub },
    select: { id: true, status: true, tokenVersion: true, worker: { select: { userId: true } } },
  });

  if (!user || user.tokenVersion !== payload.ver) return invalid;
  if (user.status !== "active") {
    return {
      error: {
        status: 403,
        body: { message: "Account is not active.", code: "ACCOUNT_INACTIVE", status: user.status },
      },
    };
  }

  return { user: { id: user.id, isWorker: Boolean(user.worker) } };
}

/** Lee el token de "Authorization: Bearer <token>". */
export function bearerToken(headers) {
  const [scheme, token] = (headers.authorization ?? "").split(" ");
  return scheme === "Bearer" && token ? token : null;
}

/**
 * Exige una sesión válida de una cuenta activa. Deja el usuario en req.user
 * ({ id, isWorker }) para que las rutas decidan con él, nunca con un id que
 * venga en el body o en la URL.
 *
 * 401 SESSION_INVALID  = no hay sesión o ya no sirve.
 * 403 ACCOUNT_INACTIVE = la sesión es válida pero la cuenta no está activa.
 * Con cualquiera de los dos códigos la app cierra la sesión y vuelve al login;
 * otros 401/403 (contraseña incorrecta, sin permiso) no la cierran.
 */
export async function requireAuth(req, res, next) {
  const token = bearerToken(req.headers);
  if (!token) {
    return res.status(401).json({ message: "Authentication required.", code: "SESSION_INVALID" });
  }

  try {
    const { user, error } = await authenticateToken(token);
    if (error) return res.status(error.status).json(error.body);
    req.user = user;
    next();
  } catch (error) {
    console.error("Error checking session:", error);
    res.status(500).json({ message: "Internal server error" });
  }
}

/**
 * Para rutas con el id de usuario en la URL (/user/:id, …): solo el propio
 * usuario puede usarlas. Va después de requireAuth.
 */
export const requireSelf = (param = "id") => (req, res, next) => {
  if (req.params[param] !== req.user.id) {
    return res.status(403).json({ message: "You can only access your own data." });
  }
  next();
};
