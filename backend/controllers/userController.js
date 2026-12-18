import bcrypt from "bcryptjs";
import { prisma } from "../database/prisma.js";
import { verifyPhoneIdToken } from "../utils/firebase.js";
import { logRegistro, mask } from "../utils/debugLog.js";
import { deactivateAccount, cleanUpDeactivatedAccount, ActiveJobsError } from "../services/accountService.js";
import { signSessionToken } from "../utils/auth.js";
import { privateUser, publicUser } from "../utils/userView.js";
import {
  toColombianE164,
  parseBirthDate,
  validateRegistration,
  sendValidationErrors,
  EMAIL_RE,
  passwordProblem,
} from "../utils/registerValidation.js";

// Solo para desarrollo local (por ejemplo, probar desde Bruno sin SMS).
// Las cuentas creadas así quedan con verified = false y firebase_uid = null.
const SKIP_PHONE_VERIFICATION = process.env.DEV_SKIP_PHONE_VERIFICATION === "true";
if (SKIP_PHONE_VERIFICATION) {
  console.warn(
    "⚠️  DEV_SKIP_PHONE_VERIFICATION=true: se pueden crear cuentas sin verificar " +
    "el celular. Nunca actives esta variable en producción."
  );
}

const userInclude = {
  worker: { include: { workerCategories: { include: { generalCategory: true } } } },
};

// El propio usuario ve todos sus datos; los demás, solo el perfil público.
// Las cuentas que no están activas no se muestran a nadie más.
export const getUser = async (req, res) => {
  try {
    const isSelf = req.params.id === req.user.id;
    const user = await prisma.appUser.findFirst({
      where: { id: req.params.id, ...(isSelf ? {} : { status: "active" }) },
      include: userInclude,
    });

    if (!user) {
      return res.status(404).json({ message: "No records found" });
    }

    res.json(isSelf ? privateUser(user) : publicUser(user));
  } catch (error) {
    if (!res.headersSent) {
      console.error("Error getting user:", error);
      res.status(500).json({ message: "Internal server error" });
    }
  }
};

// id is no longer sent by the client: Prisma generates it automatically.
// If isWorker is true, a Worker profile is created alongside the user.
export const createUser = async (req, res) => {
  try {
    const data = req.body;
    logRegistro(
      `createUser · campos: ${Object.keys(data).filter((k) => k !== "password" && k !== "phoneIdToken").join(", ")} · ` +
      `phoneIdToken: ${data.phoneIdToken ? `sí (${data.phoneIdToken.length} caracteres)` : "NO"}`
    );

    const { errors, data: clean } = validateRegistration(data);
    if (Object.keys(errors).length > 0) {
      logRegistro(`✗ Datos inválidos en: ${Object.keys(errors).join(", ")} → 400`);
      return sendValidationErrors(res, errors);
    }

    // El celular debe venir confirmado por Firebase con el código de 6 dígitos.
    const { phoneE164 } = clean;
    logRegistro(`Celular recibido "${mask(data.phone)}" → normalizado ${mask(phoneE164)}`);

    let phoneVerified = false;
    let firebaseUid = null;
    if (data.phoneIdToken) {
      try {
        const { phone: verifiedPhone, uid } = await verifyPhoneIdToken(data.phoneIdToken);
        if (verifiedPhone !== phoneE164) {
          logRegistro(`✗ No coinciden: Firebase verificó ${mask(verifiedPhone)} y el formulario trae ${mask(phoneE164)}`);
          return res.status(401).json({
            message: "The verified phone does not match the submitted phone.",
          });
        }
        phoneVerified = true;
        firebaseUid = uid;
        logRegistro("✓ El celular del token coincide con el del formulario");
      } catch (error) {
        logRegistro(`✗ Token rechazado → 401 (${error.code ?? error.message})`);
        return res.status(401).json({ message: "Phone verification failed or expired." });
      }
    } else if (!SKIP_PHONE_VERIFICATION) {
      logRegistro("✗ Llegó sin phoneIdToken y DEV_SKIP_PHONE_VERIFICATION no está activa → 400");
      return sendValidationErrors(res, {
        phoneIdToken: "Falta la verificación del celular por SMS.",
      });
    } else {
      console.warn(`⚠️  Cuenta ${mask(clean.email)} creada sin verificar el celular (modo desarrollo).`);
    }

    const passwordHash = await bcrypt.hash(clean.password, 10);

    // Usuario, perfil de trabajador y rubros van en una sola escritura anidada,
    // que Prisma ejecuta como una transacción: o se crea todo o nada. Así no
    // quedan cuentas a medias que después bloqueen el reintento con un 409.
    // La foto de perfil no se acepta aquí: se sube después con PUT /user/:id.
    const user = await prisma.appUser.create({
      data: {
        firstName: clean.firstName,
        lastName: clean.lastName,
        secondLastName: clean.secondLastName,
        dni: clean.dni,
        email: clean.email,
        // Se guarda en formato local (10 dígitos) para que el login por teléfono siga igual.
        phone: phoneE164.slice(3),
        birthDate: clean.birthDate,
        passwordHash,
        location: clean.location,
        // Por ahora "verified" significa "celular confirmado por SMS".
        verified: phoneVerified,
        // Para poder borrar ese usuario de Firebase si la cuenta se desactiva.
        firebaseUid,
        termsAcceptedAt: new Date(),
        ...(clean.isWorker && {
          worker: {
            create: {
              description: clean.description,
              workerCategories: {
                create: clean.generalCategoryIds.map((generalCategoryId) => ({ generalCategoryId })),
              },
            },
          },
        }),
      },
      include: userInclude,
    });

    logRegistro(
      `✓ Usuario creado ${user.id} · verified=${phoneVerified}` +
      (clean.isWorker ? ` · trabajador con ${clean.generalCategoryIds.length} rubro(s)` : "")
    );

    // La app queda con sesión para terminar el registro (foto de perfil).
    res.status(200).json({
      message: "User registered successfully",
      token: signSessionToken(user),
      user: privateUser(user),
    });
  } catch (error) {
    console.error("Error creating user:", error);
    if (error.code === "P2002") {
      logRegistro(`✗ Duplicado en: ${error.meta?.target ?? "campo desconocido"} → 409`);
      return res.status(409).json({
        message: "A user with that DNI, email, or phone already exists.",
      });
    }
    if (error.code === "P2003") {
      logRegistro("✗ Algún rubro no existe → 400");
      return sendValidationErrors(res, { generalCategoryIds: "Alguno de los rubros elegidos no existe." });
    }
    res.status(500).json({ message: "Error registering user" });
  }
};

// Se llama antes de enviar el SMS, para no gastar un mensaje en un registro
// que después fallaría por datos inválidos o por cédula, correo o teléfono
// repetidos. Recibe el formulario completo menos la contraseña (esa la valida
// la app y otra vez createUser).
export const checkAvailability = async (req, res) => {
  const { errors, data: clean } = validateRegistration(req.body, { requirePassword: false });
  const { email, dni, phoneE164 } = clean;
  logRegistro(`checkAvailability · correo ${mask(email)} · cédula ${mask(dni, 2)} · celular → ${mask(phoneE164)}`);

  if (Object.keys(errors).length > 0) {
    logRegistro(`✗ Datos inválidos en: ${Object.keys(errors).join(", ")} → 400`);
    return sendValidationErrors(res, errors);
  }

  try {
    const existing = await prisma.appUser.findFirst({
      // Sin distinguir mayúsculas, por si quedan correos viejos sin normalizar.
      where: { OR: [{ email: { equals: email, mode: "insensitive" } }, { dni }, { phone: phoneE164.slice(3) }] },
      select: { id: true, email: true, dni: true, phone: true },
    });

    if (existing) {
      // Solo en el log: la respuesta no dice qué dato está ocupado, a propósito.
      const taken = [
        existing.email.toLowerCase() === email && "correo",
        existing.dni === dni && "cédula",
        existing.phone === phoneE164.slice(3) && "celular",
      ].filter(Boolean);
      logRegistro(`✗ Ya registrado (${taken.join(", ")}) en el usuario ${existing.id} → 409`);
      return res.status(409).json({
        message: "A user with that DNI, email, or phone already exists.",
      });
    }

    logRegistro("✓ Datos libres → 200");
    res.status(200).json({ available: true });
  } catch (error) {
    console.error("Error checking availability:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};

export const login = async (req, res) => {
  const { password } = req.body ?? {};
  const identifier = typeof req.body?.identifier === "string" ? req.body.identifier.trim() : ""; // phone or email
  if (!identifier || typeof password !== "string") {
    return res.status(401).json({ messageFail: "Invalid credentials" });
  }

  try {
    const user = await prisma.appUser.findFirst({
      // El correo no distingue mayúsculas: Ana@x.com entra a la cuenta de ana@x.com.
      where: { OR: [{ phone: identifier }, { email: { equals: identifier, mode: "insensitive" } }] },
      include: userInclude,
    });

    if (!user) {
      return res.status(401).json({ messageFail: "Invalid credentials" });
    }

    const passwordMatches = await bcrypt.compare(password, user.passwordHash);
    if (!passwordMatches) {
      return res.status(401).json({ messageFail: "Invalid credentials" });
    }

    // Una cuenta desactivada ya no coincide con ningún correo ni celular, así
    // que en la práctica esto solo lo alcanza una cuenta en revisión.
    if (user.status !== "active") {
      return res.status(403).json({ messageFail: "Account is not active", status: user.status });
    }

    return res.status(200).json({
      messageSuccess: "Login successful",
      token: signSessionToken(user),
      user: privateUser(user),
    });
  } catch (error) {
    console.error("Error en login:", error);
    return res.status(500).json({ messageFail: "Server error" });
  }
};

// Campos de AppUser que el usuario puede cambiar por su cuenta. La cédula, el
// estado, "verified" y la contraseña no se cambian por aquí. El celular
// tampoco: es con lo que se recupera la cuenta, así que cambiarlo exigirá
// verificar el número nuevo por SMS.
const EDITABLE_USER_FIELDS = ["firstName", "lastName", "secondLastName", "email", "location", "profilePhoto", "birthDate"];

export const updateUser = async (req, res) => {
  try {
    const userId = req.user.id;
    const body = req.body ?? {};

    if (body.phone !== undefined) {
      const current = await prisma.appUser.findUnique({ where: { id: userId }, select: { phone: true } });
      const requested = toColombianE164(body.phone)?.slice(3);
      if (requested !== current?.phone) {
        return res.status(400).json({
          message: "The phone number cannot be changed from the profile.",
          code: "PHONE_CHANGE_NOT_ALLOWED",
        });
      }
    }

    const data = {};
    for (const field of EDITABLE_USER_FIELDS) {
      if (body[field] !== undefined) data[field] = body[field];
    }
    if (data.email !== undefined) {
      data.email = String(data.email).trim().toLowerCase();
      if (!EMAIL_RE.test(data.email) || data.email.length > 254) {
        return res.status(400).json({ message: "Invalid email." });
      }
      // El índice único distingue mayúsculas; esta revisión no.
      const taken = await prisma.appUser.findFirst({
        where: { id: { not: userId }, email: { equals: data.email, mode: "insensitive" } },
        select: { id: true },
      });
      if (taken) return res.status(409).json({ message: "That email is already in use." });
    }
    if (data.birthDate) {
      data.birthDate = parseBirthDate(data.birthDate);
      if (isNaN(data.birthDate.getTime())) {
        return res.status(400).json({ message: "Invalid birthDate." });
      }
    }

    // Estos dos viven en Worker/WorkerCategory, no en AppUser.
    const { description, generalCategoryIds } = body;

    if (Object.keys(data).length > 0) {
      await prisma.appUser.update({ where: { id: userId }, data });
    }

    if (description !== undefined) {
      await prisma.worker.update({ where: { userId }, data: { description } });
    }

    if (Array.isArray(generalCategoryIds)) {
      const categoryIds = generalCategoryIds.map(Number);
      await prisma.workerCategory.deleteMany({ where: { workerId: userId } });
      await prisma.workerCategory.createMany({
        data: categoryIds.map((generalCategoryId) => ({ workerId: userId, generalCategoryId })),
        skipDuplicates: true,
      });
    }

    res.json({ message: "Data updated successfully" });
  } catch (error) {
    if (error.code === "P2025") {
      return res.status(404).json({ message: "Record not found" });
    }
    if (error.code === "P2002") {
      return res.status(409).json({ message: "That email is already in use." });
    }
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// Convierte a un cliente existente en trabajador: crea su fila en Worker
// (si todavía no la tiene) y le asigna los rubros elegidos. Es idempotente,
// así que también sirve si alguien reintenta tras un error de red.
export const activateWorker = async (req, res) => {
  try {
    const userId = req.user.id;
    const { description, generalCategoryIds, location } = req.body;

    if (!description || !Array.isArray(generalCategoryIds) || generalCategoryIds.length === 0) {
      return res.status(400).json({
        message: "'description' y al menos un rubro en 'generalCategoryIds' son obligatorios.",
      });
    }

    const user = await prisma.appUser.findUnique({ where: { id: userId } });
    if (!user) {
      return res.status(404).json({ message: "El usuario no existe." });
    }

    const categoryIds = generalCategoryIds.map(Number);
    const matchingCategories = await prisma.generalCategory.findMany({
      where: { id: { in: categoryIds } },
    });
    if (matchingCategories.length !== categoryIds.length) {
      return res.status(404).json({ message: "Uno o más rubros no existen." });
    }

    await prisma.worker.upsert({
      where: { userId },
      create: { userId, description },
      update: { description },
    });

    if (location) {
      await prisma.appUser.update({ where: { id: userId }, data: { location } });
    }

    await prisma.workerCategory.deleteMany({ where: { workerId: userId } });
    await prisma.workerCategory.createMany({
      data: categoryIds.map((generalCategoryId) => ({ workerId: userId, generalCategoryId })),
      skipDuplicates: true,
    });

    res.json({ message: "Perfil de trabajador activado correctamente" });
  } catch (error) {
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// Recuperar la contraseña exige demostrar que el celular de la cuenta es
// propio: la app manda el ID token que Firebase entrega tras confirmar el
// código SMS, igual que en el registro. Cambiarla cierra todas las sesiones.
export const resetPassword = async (req, res) => {
  const { phoneIdToken, newPassword } = req.body ?? {};

  if (!phoneIdToken || !newPassword) {
    return res.status(400).json({ message: "phoneIdToken and newPassword are required." });
  }
  // Mismas reglas que en el registro.
  const problem = passwordProblem(newPassword);
  if (problem) {
    return sendValidationErrors(res, { newPassword: problem });
  }

  let verifiedPhone;
  try {
    ({ phone: verifiedPhone } = await verifyPhoneIdToken(phoneIdToken));
  } catch {
    return res.status(401).json({ message: "Phone verification failed or expired." });
  }

  try {
    const localPhone = toColombianE164(verifiedPhone)?.slice(3);
    const user = localPhone
      ? await prisma.appUser.findFirst({ where: { phone: localPhone, status: "active" } })
      : null;
    if (!user) {
      return res.status(404).json({ message: "There is no account with that phone number." });
    }

    const passwordHash = await bcrypt.hash(newPassword, 10);
    await prisma.appUser.update({
      where: { id: user.id },
      data: { passwordHash, tokenVersion: { increment: 1 } },
    });

    res.json({ message: "Password updated." });
  } catch (error) {
    console.error("Error resetting password:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// Irreversible: bloquea la cuenta y reemplaza sus datos personales por valores
// neutros. Además de la sesión pide la contraseña, para que un celular
// desbloqueado en manos de otro no baste para borrar la cuenta.
export const deactivateUser = async (req, res) => {
  const userId = req.user.id;
  const { password } = req.body ?? {};

  if (!password) {
    return res.status(400).json({ message: "password is required." });
  }

  try {
    const user = await prisma.appUser.findUnique({
      where: { id: userId },
      select: { passwordHash: true, status: true },
    });
    if (!user || user.status === "deactivated") {
      return res.status(404).json({ message: "User not found." });
    }

    const passwordMatches = await bcrypt.compare(password, user.passwordHash);
    if (!passwordMatches) {
      return res.status(401).json({ message: "Invalid password." });
    }

    const leftovers = await deactivateAccount(userId);
    console.log(`[desactivar] Cuenta ${userId} desactivada.`);

    // La cuenta ya quedó bloqueada: el resto se limpia sin hacer esperar a la app.
    cleanUpDeactivatedAccount(userId, leftovers).catch((error) =>
      console.error(`[desactivar] Limpieza de ${userId} interrumpida:`, error)
    );

    res.json({ message: "Account deactivated." });
  } catch (error) {
    if (error instanceof ActiveJobsError) {
      return res.status(409).json({
        message: "Finish your jobs in progress before deactivating the account.",
        code: "ACTIVE_JOBS",
      });
    }
    console.error("Error deactivating user:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};
