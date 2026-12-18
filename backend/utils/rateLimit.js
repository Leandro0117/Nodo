import rateLimit from "express-rate-limit";

// Límite de intentos por IP en las rutas públicas de la cuenta, para frenar
// a quien prueba contraseñas o consulta qué cédulas y correos existen.
//
// Los contadores viven en memoria: se reinician al reiniciar el servidor y no
// se comparten entre instancias. Si algún día corre más de una, hay que pasarlos
// a Redis.
//
// RATE_LIMIT_DISABLED=true los apaga (solo para pruebas locales).
// TRUST_PROXY=1 hace falta si el backend está detrás de un proxy o balanceador
// (Railway, un load balancer de AWS, nginx): sin eso, todos los usuarios
// parecen venir de la IP del proxy y se bloquean entre ellos.

const disabled = process.env.RATE_LIMIT_DISABLED === "true";

function limiter({ minutes, max, skipSuccessfulRequests = false }) {
  return rateLimit({
    windowMs: minutes * 60 * 1000,
    limit: max,
    skipSuccessfulRequests,
    standardHeaders: "draft-7",
    legacyHeaders: false,
    skip: () => disabled,
    handler: (req, res, next, options) => {
      console.warn(`[rate-limit] ${req.ip} superó el límite en ${req.method} ${req.originalUrl}`);
      res.status(options.statusCode).json({
        code: "TOO_MANY_REQUESTS",
        message: `Demasiados intentos. Espera ${minutes} minutos e inténtalo de nuevo.`,
        messageFail: "Too many attempts",
      });
    },
  });
}

/** Login: 10 intentos fallidos cada 15 minutos. Los exitosos no cuentan. */
export const loginLimiter = limiter({ minutes: 15, max: 10, skipSuccessfulRequests: true });

/** Revisión previa al SMS del registro: 20 cada 15 minutos. */
export const availabilityLimiter = limiter({ minutes: 15, max: 20 });

/** Creación de cuentas: 10 por hora. */
export const createUserLimiter = limiter({ minutes: 60, max: 10 });

/** Cambio de contraseña con SMS: 5 cada 15 minutos. */
export const resetPasswordLimiter = limiter({ minutes: 15, max: 5 });
