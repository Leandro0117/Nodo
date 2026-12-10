import { Router } from "express";
import {
  createRating,
  getUserRatings,
  getMyRatingForService,
} from "../controllers/reviewController.js";
import { requireAuth } from "../utils/auth.js";

const reviewRouter = Router();

reviewRouter.post("/api/review", requireAuth, createRating);
reviewRouter.get("/api/ratingsByUserId/:userId", requireAuth, getUserRatings);
// La reseña que el usuario de la sesión dejó en ese servicio (404 si aún no calificó).
reviewRouter.get("/api/myReview/:serviceId", requireAuth, getMyRatingForService);

export default reviewRouter;
