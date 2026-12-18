// Reglas del formulario de registro. Son las mismas que aplica la app
// (frontend/lib/features/register/logic/register_rules.dart): si cambias una,
// cambia la otra. El backend no confía en la app porque la API se puede
// llamar directamente.

export const MIN_AGE = 18;
const NAME_MAX = 50;
const DESCRIPTION_MAX = 500;
// bcrypt solo usa los primeros 72 bytes de la contraseña.
const PASSWORD_MAX = 72;

const NAME_RE = /^[a-zA-ZáéíóúÁÉÍÓÚüÜñÑ\s]+$/;
const DNI_RE = /^\d{6,10}$/;
export const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

// Normaliza un celular colombiano a E.164 (+573001234567). Acepta
// "3001234567", "300 123 4567", "573001234567" o "+573001234567".
// Devuelve null si no es un celular válido (10 dígitos que empiezan por 3).
export function toColombianE164(phone) {
  const digits = String(phone ?? "").replace(/\D/g, "");
  const local = digits.length === 12 && digits.startsWith("57") ? digits.slice(2) : digits;
  return /^3\d{9}$/.test(local) ? `+57${local}` : null;
}

// La app manda "dd/MM/yyyy"; también se acepta ISO ("yyyy-MM-dd").
export function parseBirthDate(value) {
  const ddmmyyyy = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(String(value ?? ""));
  if (ddmmyyyy) {
    const [, day, month, year] = ddmmyyyy.map(Number);
    const date = new Date(year, month - 1, day);
    // Descarta fechas que no existen, como 31/02/2000.
    if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
      return new Date(NaN);
    }
    return date;
  }
  return new Date(value);
}

export function ageOn(birthDate, today = new Date()) {
  let age = today.getFullYear() - birthDate.getFullYear();
  const monthDiff = today.getMonth() - birthDate.getMonth();
  if (monthDiff < 0 || (monthDiff === 0 && today.getDate() < birthDate.getDate())) age--;
  return age;
}

/** null si la contraseña es válida; si no, el motivo para mostrar al usuario. */
export function passwordProblem(password) {
  if (typeof password !== "string" || password.length < 8) {
    return "La contraseña debe tener mínimo 8 caracteres.";
  }
  if (password.length > PASSWORD_MAX) {
    return `La contraseña puede tener máximo ${PASSWORD_MAX} caracteres.`;
  }
  if (!/[a-z]/.test(password) || !/[A-Z]/.test(password)) {
    return "La contraseña debe combinar mayúsculas y minúsculas.";
  }
  if (!/\d/.test(password)) return "La contraseña debe incluir al menos un número.";
  if (!/[^A-Za-z0-9]/.test(password)) return "La contraseña debe incluir al menos un símbolo.";
  return null;
}

const str = (value) => (typeof value === "string" ? value.trim() : "");

function checkName(errors, field, value, { required }) {
  if (!value) {
    if (required) errors[field] = "Este campo es obligatorio.";
    return;
  }
  if (value.length > NAME_MAX) errors[field] = `Máximo ${NAME_MAX} caracteres.`;
  else if (!NAME_RE.test(value)) errors[field] = "Solo se permiten letras.";
}

/**
 * Valida y limpia los datos del registro.
 *
 * Devuelve { errors, data }. Si errors tiene claves, el registro no sigue;
 * los mensajes están en español porque la app los muestra tal cual.
 * Con { requirePassword: false } sirve para la revisión previa al SMS, que
 * no recibe la contraseña.
 */
export function validateRegistration(body, { requirePassword = true } = {}) {
  const input = body ?? {};
  const errors = {};

  const firstName = str(input.firstName);
  const lastName = str(input.lastName);
  const secondLastName = str(input.secondLastName);
  checkName(errors, "firstName", firstName, { required: true });
  checkName(errors, "lastName", lastName, { required: true });
  checkName(errors, "secondLastName", secondLastName, { required: false });

  const dni = str(input.dni);
  if (!DNI_RE.test(dni)) errors.dni = "La cédula debe tener entre 6 y 10 dígitos.";

  // Los correos se guardan en minúsculas: Ana@x.com y ana@x.com son el mismo.
  const email = str(input.email).toLowerCase();
  if (!EMAIL_RE.test(email) || email.length > 254) errors.email = "Ingresa un correo electrónico válido.";

  const phoneE164 = toColombianE164(input.phone);
  if (!phoneE164) errors.phone = "Ingresa un celular de 10 dígitos que empiece por 3.";

  const birthDate = parseBirthDate(input.birthDate);
  if (isNaN(birthDate.getTime())) {
    errors.birthDate = "La fecha de nacimiento no es válida.";
  } else if (birthDate > new Date() || birthDate.getFullYear() < 1900) {
    errors.birthDate = "La fecha de nacimiento no es válida.";
  } else if (ageOn(birthDate) < MIN_AGE) {
    errors.birthDate = `Debes tener al menos ${MIN_AGE} años para registrarte.`;
  }

  if (requirePassword) {
    const problem = passwordProblem(input.password);
    if (problem) errors.password = problem;
  }

  if (input.termsAccepted !== true) {
    errors.termsAccepted = "Debes aceptar los Términos y Condiciones y la Política de Privacidad.";
  }

  const isWorker = input.isWorker === true;
  let location = null;
  let description = null;
  let generalCategoryIds = [];
  if (isWorker) {
    location = str(input.location) || null;
    if (!location) errors.location = "Selecciona tu ubicación o zona de servicio.";

    description = str(input.description) || null;
    if (!description) errors.description = "Describe brevemente tus servicios.";
    else if (description.length > DESCRIPTION_MAX) {
      errors.description = `Máximo ${DESCRIPTION_MAX} caracteres.`;
    }

    const ids = Array.isArray(input.generalCategoryIds) ? input.generalCategoryIds : [];
    generalCategoryIds = [...new Set(ids.map(Number))];
    if (generalCategoryIds.length === 0 || generalCategoryIds.some((id) => !Number.isInteger(id) || id <= 0)) {
      errors.generalCategoryIds = "Selecciona al menos un rubro válido.";
    }
  }

  return {
    errors,
    data: {
      firstName,
      lastName,
      secondLastName: secondLastName || null,
      dni,
      email,
      phoneE164,
      birthDate,
      password: input.password,
      isWorker,
      location,
      description,
      generalCategoryIds,
    },
  };
}

/** Respuesta 400 uniforme: la app muestra el primer mensaje de "errors". */
export function sendValidationErrors(res, errors) {
  return res.status(400).json({
    code: "VALIDATION_ERROR",
    message: Object.values(errors)[0],
    errors,
  });
}
