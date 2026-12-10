import { prisma } from "../database/prisma.js";
import { saveNotification } from "../services/notificationService.js";
import { postInclude, serializePost } from "./postController.js";
import { applicantUser } from "../utils/userView.js";

/**
 * Busca la postulación de la URL junto con su publicación y comprueba que el
 * usuario de la sesión sea una de las dos partes. Devuelve
 * { application, isWorker, isOwner } o null si ya respondió 404/403.
 */
async function findApplicationForParticipant(req, res) {
  const application = await prisma.application.findUnique({
    where: { id: req.params.id },
    include: { post: { select: { id: true, clientId: true, status: true, title: true } } },
  });
  if (!application) {
    res.status(404).json({ message: "Application not found" });
    return null;
  }
  const isWorker = application.workerId === req.user.id;
  const isOwner = application.post.clientId === req.user.id;
  if (!isWorker && !isOwner) {
    res.status(403).json({ message: "You are not part of this application." });
    return null;
  }
  return { application, isWorker, isOwner };
}

// Business rule (not expressible as a constraint): a worker can re-apply to
// the same post if their last application was 'withdrawn', but NOT if it
// was 'rejected'.
export const apply = async (req, res) => {
  const { postId } = req.body;
  const workerId = req.user.id;

  if (!req.user.isWorker) {
    return res.status(403).json({ message: "Only workers can apply." });
  }

  try {
    // La publicación de una cuenta que ya no está activa no admite postulaciones.
    const post = await prisma.post.findFirst({ where: { id: postId, client: { status: "active" } } });
    if (!post) {
      return res.status(404).json({ message: "Post not found" });
    }
    if (post.clientId === workerId) {
      return res.status(403).json({ message: "You cannot apply to your own post." });
    }

    const lastApplication = await prisma.application.findFirst({
      where: { postId, workerId },
      orderBy: { applicationDate: "desc" },
    });

    if (lastApplication?.status === "rejected") {
      return res.status(409).json({
        message: "You were already rejected for this post and cannot re-apply.",
      });
    }

    const client = await prisma.appUser.findUnique({ where: { id: post.clientId } });

    const application = await prisma.application.create({
      data: { postId, workerId, status: "pending" },
    });

    if (!client?.fcmToken) {
      return res.status(200).json({
        message: "Application created successfully but the client has no FCM token",
        application,
      });
    }

    await saveNotification(
      post.clientId,
      "request",
      "New application",
      "A worker has applied to your post",
      { postId: postId.toString(), workerId: workerId.toString() }
    );

    res.status(200).json({ message: "Application created and notification sent successfully", application });
  } catch (error) {
    console.error("Error applying:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};

export const getApplication = async (req, res) => {
  try {
    const found = await findApplicationForParticipant(req, res);
    if (!found) return;
    const { post, ...application } = found.application;
    res.json(application);
  } catch (error) {
    console.error("Error fetching application:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};

export const getApplicationsByUserId = async (req, res) => {
  try {
    const applications = await prisma.application.findMany({
      where: { workerId: req.params.id },
      include: {
        service: true,
        post: {
          include: { ...postInclude, client: { select: { firstName: true, status: true } } },
        },
      },
    });

    if (applications.length === 0) {
      return res.status(204).json({ message: "No records found" });
    }

    // El trabajador conserva su historial aunque el dueño de la publicación ya
    // no esté activo: se le muestra como "no disponible" en vez de ocultarla.
    // Esas publicaciones no traen fotos (ya se borraron de Storage) ni
    // descripción (puede tener datos que identifiquen a quien se fue).
    const withPosts = applications.map(({ post, ...application }) => {
      const { client, ...rest } = post;
      const available = client.status === "active";
      return {
        ...application,
        post: {
          ...serializePost(rest),
          ...(available ? {} : { description: null, photos: [] }),
          clientName: client.firstName,
          available,
        },
      };
    });

    res.status(200).json(withPosts);
  } catch (error) {
    if (!res.headersSent) {
      res.status(500).json({ message: error.message });
    }
  }
};

// Solo el dueño de la publicación ve quiénes se postularon.
export const getApplicationsByPostId = async (req, res) => {
  try {
    const post = await prisma.post.findUnique({ where: { id: req.params.id }, select: { clientId: true } });
    if (!post) {
      return res.status(404).json({ message: "Post not found" });
    }
    if (post.clientId !== req.user.id) {
      return res.status(403).json({ message: "Only the owner can see the applications of this post." });
    }

    const applications = await prisma.application.findMany({
      where: { postId: req.params.id },
      include: {
        worker: {
          include: {
            user: true,
            workerCategories: { include: { generalCategory: true } },
          },
        },
        service: true,
      },
    });

    if (applications.length === 0) {
      return res.status(204).json({ message: "No records found" });
    }

    const sanitized = applications.map((application) => ({
      ...application,
      worker: { ...application.worker, user: applicantUser(application.worker.user) },
    }));

    res.status(200).json(sanitized);
  } catch (error) {
    if (!res.headersSent) {
      res.status(500).json({ message: error.message });
    }
  }
};

// Quién puede mover una postulación:
//  - el dueño de la publicación la acepta o la rechaza mientras esté pendiente;
//  - el trabajador la retira (withdrawn) mientras no esté aceptada.
export const updateApplication = async (req, res) => {
  const { status } = req.body ?? {};

  try {
    const found = await findApplicationForParticipant(req, res);
    if (!found) return;
    const { application, isWorker, isOwner } = found;
    const applicationId = application.id;

    if (status === "accepted" || status === "rejected") {
      if (!isOwner) {
        return res.status(403).json({ message: "Only the owner of the post can accept or reject applications." });
      }
      if (application.status !== "pending") {
        return res.status(409).json({ message: `The application is already ${application.status}.` });
      }
    } else if (status === "withdrawn") {
      if (!isWorker) {
        return res.status(403).json({ message: "Only the worker can withdraw the application." });
      }
      if (application.status !== "pending") {
        return res.status(409).json({ message: `The application is already ${application.status}.` });
      }
    } else {
      return res.status(400).json({ message: "status must be accepted, rejected or withdrawn." });
    }

    if (status === "accepted") {
      if (application.post.status !== "pending") {
        return res.status(409).json({ message: "This post already has a worker assigned or is closed." });
      }

      await prisma.$transaction([
        prisma.application.updateMany({
          where: { postId: application.postId, id: { not: applicationId }, status: "pending" },
          data: { status: "rejected" },
        }),
        prisma.application.update({
          where: { id: applicationId },
          data: { status: "accepted" },
        }),
        prisma.post.update({
          where: { id: application.postId },
          data: { status: "in_progress" },
        }),
        prisma.service.create({
          data: { applicationId, status: "in_progress" },
        }),
      ]);

      await saveNotification(
        application.workerId,
        "application_accepted",
        "You got the job!",
        `The client accepted your application for "${application.post.title}". You can start the conversation to coordinate details.`,
        { postId: application.postId, applicationId }
      );

      return res.json({ message: "Application updated successfully" });
    }

    await prisma.application.update({
      where: { id: applicationId },
      data: { status },
    });

    res.json({ message: "Application updated successfully" });
  } catch (error) {
    console.error("Error updating application:", error);
    res.status(500).json({ message: "Internal server error" });
  }
};

// El trabajador borra su postulación (la app lo usa para "retirarse"). Una
// postulación aceptada ya tiene un servicio y no se puede borrar.
export const deleteApplication = async (req, res) => {
  try {
    const found = await findApplicationForParticipant(req, res);
    if (!found) return;
    if (!found.isWorker) {
      return res.status(403).json({ message: "Only the worker can delete the application." });
    }
    if (found.application.status === "accepted") {
      return res.status(409).json({ message: "An accepted application cannot be deleted." });
    }

    await prisma.application.delete({ where: { id: found.application.id } });
    res.json({ message: "Record deleted successfully" });
  } catch (error) {
    if (error.code === "P2003") {
      return res.status(409).json({
        message: "Cannot delete: this application has an associated service or other related records.",
      });
    }
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};
