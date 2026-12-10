import { prisma } from "../database/prisma.js";

export const MAX_MESSAGE_LENGTH = 2000;

const OPEN_POST_STATUSES = ["pending", "in_progress"];
const OPEN_APPLICATION_STATUSES = ["pending", "accepted"];

/**
 * Cada conversación cuelga de una postulación y solo la ven sus dos partes:
 * el trabajador que se postuló y el dueño de la publicación.
 *
 * Se puede escribir mientras la postulación siga viva (pendiente o aceptada) y
 * la publicación no esté cerrada; después el historial queda de solo lectura.
 *
 * Devuelve { application, canWrite } o { error: { status, message } }.
 */
export async function getChatAccess(userId, { applicationId, conversationId }) {
  let resolvedApplicationId = applicationId;

  if (conversationId) {
    const conversation = await prisma.conversation.findUnique({
      where: { id: conversationId },
      select: { applicationId: true },
    });
    if (!conversation) return { error: { status: 404, message: "Conversation not found." } };
    resolvedApplicationId = conversation.applicationId;
  }

  const application = await prisma.application.findUnique({
    where: { id: resolvedApplicationId },
    select: {
      id: true,
      status: true,
      workerId: true,
      post: { select: { clientId: true, status: true } },
    },
  });
  if (!application) return { error: { status: 404, message: "Application not found." } };

  const isParticipant = userId === application.workerId || userId === application.post.clientId;
  if (!isParticipant) {
    return { error: { status: 403, message: "Only the worker and the post owner can use this chat." } };
  }

  const canWrite =
    OPEN_APPLICATION_STATUSES.includes(application.status) &&
    OPEN_POST_STATUSES.includes(application.post.status);

  return { application, canWrite };
}

/** Valida el texto y guarda el mensaje. Devuelve { message } o { error }. */
export async function saveChatMessage(conversationId, senderId, content) {
  const text = typeof content === "string" ? content.trim() : "";
  if (!text) return { error: { status: 400, message: "content is required." } };
  if (text.length > MAX_MESSAGE_LENGTH) {
    return { error: { status: 400, message: `content must be at most ${MAX_MESSAGE_LENGTH} characters.` } };
  }

  const message = await prisma.message.create({
    data: { conversationId, senderId, content: text, status: "sent" },
    select: { id: true, senderId: true, content: true, sentAt: true, status: true },
  });
  return { message };
}
