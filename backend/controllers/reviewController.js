import { prisma } from "../database/prisma.js";

const MAX_COMMENT_LENGTH = 1000;

// POST /api/review
// body: { serviceId, score, comment? }
// Califica quien tiene la sesión, y siempre a la otra parte del servicio:
// el trabajador al cliente o el cliente al trabajador.
export const createRating = async (req, res) => {
  try {
    const { serviceId, score, comment } = req.body;

    if (!serviceId || score == null) {
      return res.status(400).json({ message: "Missing required fields." });
    }

    if (!Number.isInteger(score) || score < 1 || score > 5) {
      return res.status(400).json({ message: "Score must be an integer between 1 and 5." });
    }

    const text = typeof comment === "string" ? comment.trim() : "";
    if (text.length > MAX_COMMENT_LENGTH) {
      return res.status(400).json({ message: `Comment must be at most ${MAX_COMMENT_LENGTH} characters.` });
    }

    const service = await prisma.service.findUnique({
      where: { id: serviceId },
      select: {
        status: true,
        application: { select: { workerId: true, post: { select: { clientId: true } } } },
      },
    });
    if (!service) {
      return res.status(404).json({ message: "Service not found." });
    }

    const { workerId } = service.application;
    const { clientId } = service.application.post;
    if (req.user.id !== workerId && req.user.id !== clientId) {
      return res.status(403).json({ message: "Only the worker and the client of this service can rate it." });
    }

    if (service.status !== "completed") {
      return res.status(400).json({ message: "Cannot rate a service that is not completed." });
    }

    const review = await prisma.review.create({
      data: {
        serviceId,
        reviewerId: req.user.id,
        reviewedId: req.user.id === workerId ? clientId : workerId,
        rating: score,
        comment: text || null,
      },
    });

    res.status(201).json({ ...review, message: "Rating submitted successfully." });
  } catch (error) {
    if (error.code === "P2002") {
      return res.status(409).json({ message: "You already rated this service." });
    }
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// GET /api/ratingsByUserId/:userId
// Devuelve { asWorker: { avg, count }, asClient: { avg, count } }
export const getUserRatings = async (req, res) => {
  try {
    const { userId } = req.params;

    const [workerReviews, clientReviews] = await Promise.all([
      // Calificaciones recibidas actuando como TRABAJADOR
      prisma.review.findMany({
        where: {
          reviewedId: userId,
          service: { application: { workerId: userId } },
        },
        select: { rating: true },
      }),
      // Calificaciones recibidas actuando como CLIENTE
      prisma.review.findMany({
        where: {
          reviewedId: userId,
          service: { application: { post: { clientId: userId } } },
        },
        select: { rating: true },
      }),
    ]);

    const avg = (reviews) =>
      reviews.length === 0
        ? null
        : reviews.reduce((sum, r) => sum + r.rating, 0) / reviews.length;

    res.json({
      asWorker: { avg: avg(workerReviews), count: workerReviews.length },
      asClient: { avg: avg(clientReviews), count: clientReviews.length },
    });
  } catch (error) {
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// GET /api/myReview/:serviceId
// La calificación que el usuario de la sesión dejó en ese servicio (para saber si ya calificó).
export const getMyRatingForService = async (req, res) => {
  try {
    const review = await prisma.review.findUnique({
      where: {
        reviewerId_serviceId: {
          reviewerId: req.user.id,
          serviceId: req.params.serviceId,
        },
      },
    });

    if (!review) {
      return res.status(404).json({ message: "Rating not found." });
    }

    res.json(review);
  } catch (error) {
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};
