import { Router } from "express";
import {
  getOrCreateConversation,
  getMessages,
  sendMessage,
} from "../controllers/conversationController.js";
import { requireAuth } from "../utils/auth.js";

const conversationRouter = Router();

// Devuelve la conversación de la postulación; la crea la primera vez.
conversationRouter.get("/api/conversationByApplicationId/:applicationId", requireAuth, getOrCreateConversation);
conversationRouter.get("/api/messages/:conversationId", requireAuth, getMessages);
// Alternativa por HTTP al WebSocket /chat.
conversationRouter.post("/api/message", requireAuth, sendMessage);

export default conversationRouter;
