import { prisma } from "../database/prisma.js";
import { getChatAccess, saveChatMessage } from "../services/chatAccess.js";

// Devuelve la conversación de una postulación (la crea la primera vez).
// canWrite le dice a la app si debe mostrar el chat como solo lectura.
export const getOrCreateConversation = async (req, res) => {
  const { applicationId } = req.params;
  try {
    const access = await getChatAccess(req.user.id, { applicationId });
    if (access.error) {
      return res.status(access.error.status).json({ message: access.error.message });
    }

    const conversation = await prisma.conversation.upsert({
      where: { applicationId },
      update: {},
      create: { applicationId },
    });
    res.json({ ...conversation, canWrite: access.canWrite });
  } catch (e) {
    console.error("Error in getOrCreateConversation:", e);
    res.status(500).json({ message: "Error fetching conversation." });
  }
};

export const getMessages = async (req, res) => {
  const { conversationId } = req.params;
  try {
    const access = await getChatAccess(req.user.id, { conversationId });
    if (access.error) {
      return res.status(access.error.status).json({ message: access.error.message });
    }

    const messages = await prisma.message.findMany({
      where: { conversationId },
      orderBy: { sentAt: "asc" },
      select: { id: true, senderId: true, content: true, sentAt: true, status: true },
    });
    res.json(messages);
  } catch (e) {
    console.error("Error in getMessages:", e);
    res.status(500).json({ message: "Error fetching messages." });
  }
};

// Alternativa por HTTP al WebSocket. El remitente siempre es el de la sesión.
export const sendMessage = async (req, res) => {
  const { conversationId, content } = req.body;
  if (!conversationId) {
    return res.status(400).json({ message: "conversationId is required." });
  }
  try {
    const access = await getChatAccess(req.user.id, { conversationId });
    if (access.error) {
      return res.status(access.error.status).json({ message: access.error.message });
    }
    if (!access.canWrite) {
      return res.status(409).json({ message: "This chat is closed." });
    }

    const { message, error } = await saveChatMessage(conversationId, req.user.id, content);
    if (error) return res.status(error.status).json({ message: error.message });
    res.status(201).json(message);
  } catch (e) {
    console.error("Error in sendMessage:", e);
    res.status(500).json({ message: "Error sending message." });
  }
};
