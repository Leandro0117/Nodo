import { createServer } from "http";
import express from "express";
import cors from "cors";
import userRouter from "./routes/usersRoutes.js";
import postRouter from "./routes/postsRoutes.js";
import categoryRouter from "./routes/categoriesRoutes.js";
import notificationRouter from "./routes/notificationsRoutes.js";
import applicationRouter from "./routes/applicationsRoutes.js";
import tokenRouter from "./routes/tokenRoutes.js";
import reportRouter from "./routes/reportsRoutes.js";
import jobRouter from "./routes/jobsRoutes.js";
import storageRoutes from "./routes/storageRoutes.js";
import locationRouter from "./routes/locationsRoutes.js";
import conversationRouter from "./routes/conversationRoutes.js";
import reviewRouter from "./routes/reviewsRoutes.js";
import { setupChatWebSocket } from "./ws/chatWsServer.js";

const app = express();
// Detrás de un proxy (Railway, balanceador de AWS) hay que confiar en él para
// leer la IP real del cliente; la usa el límite de intentos (utils/rateLimit.js).
if (process.env.TRUST_PROXY) {
  const hops = Number(process.env.TRUST_PROXY);
  app.set("trust proxy", Number.isNaN(hops) ? process.env.TRUST_PROXY : hops);
}
app.use(cors());
app.use(express.json());

// Una línea por petición: si una llamada de la app no aparece aquí, nunca
// llegó al backend (URL equivocada, servidor caído, CORS o red).
app.use((req, res, next) => {
  const start = Date.now();
  res.on("finish", () => {
    console.log(`[http] ${req.method} ${req.originalUrl} → ${res.statusCode} (${Date.now() - start} ms)`);
  });
  next();
});

app.use(userRouter);
app.use(postRouter);
app.use(categoryRouter);
app.use(notificationRouter);
app.use(applicationRouter);
app.use(tokenRouter);
app.use(reportRouter);
app.use(jobRouter);
app.use(storageRoutes);
app.use(locationRouter);
app.use(conversationRouter);
app.use(reviewRouter);

const PORT = process.env.PORT || 3001;
const server = createServer(app);
setupChatWebSocket(server);

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Server running on port ${PORT}`);
});
