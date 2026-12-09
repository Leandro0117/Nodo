// routes/storageRoutes.js
import express from "express";
import path from "path";
import { generateUploadUrl } from "../services/storageService.js";
import { requireAuth } from "../utils/auth.js";

const storageRoutes = express.Router();

// URL firmada para subir la foto de perfil. El nombre lo decide el servidor
// ("<id del usuario>_<archivo>"), así nadie puede pisar la foto de otro: del
// fileName que manda la app solo se usa el nombre del archivo, sin carpetas
// ni el prefijo de id que la app ya agregaba.
storageRoutes.get("/api/generateUploadUrl", requireAuth, async (req, res) => {
  try {
    const { fileName, contentType } = req.query;

    if (!fileName) {
      return res.status(400).json({ error: "Falta el parámetro fileName" });
    }
    if (contentType && !String(contentType).startsWith("image/")) {
      return res.status(400).json({ error: "Solo se pueden subir imágenes" });
    }

    const userId = req.user.id;
    let base = path.basename(String(fileName)).replace(/[^\w.-]/g, "_");
    if (base.toLowerCase().startsWith(`${userId.toLowerCase()}_`)) {
      base = base.slice(userId.length + 1);
    }

    const url = await generateUploadUrl(`${userId}_${base}`, contentType);
    res.json({ url });
  } catch (error) {
    console.error("Error generando URL firmada:", error);
    res.status(500).json({ error: "Error generando URL firmada" });
  }
});

export default storageRoutes;
