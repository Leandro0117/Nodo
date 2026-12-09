// Qué datos de un usuario ve cada quién. Los campos internos (hash de la
// contraseña, versión de sesión, uid de Firebase, token push) no salen nunca.

const INTERNAL_FIELDS = ["passwordHash", "tokenVersion", "firebaseUid", "fcmToken"];

function omit(obj, fields) {
  if (!obj) return obj;
  const copy = { ...obj };
  for (const field of fields) delete copy[field];
  return copy;
}

/** El propio usuario: todos sus datos menos los internos. */
export function privateUser(user) {
  return omit(user, INTERNAL_FIELDS);
}

/**
 * Lo que ve el cliente de un trabajador que se postuló a su publicación:
 * necesita contactarlo, así que incluye correo y celular, pero no la cédula
 * ni la fecha de nacimiento.
 */
export function applicantUser(user) {
  return omit(user, [...INTERNAL_FIELDS, "dni", "birthDate"]);
}

/** Cualquier otro usuario con sesión: perfil público, sin datos de contacto. */
export function publicUser(user) {
  if (!user) return user;
  const { id, firstName, lastName, profilePhoto, location, verified, registrationDate, worker } = user;
  return { id, firstName, lastName, profilePhoto, location, verified, registrationDate, worker };
}
