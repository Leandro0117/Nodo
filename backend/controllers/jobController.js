import { prisma } from "../database/prisma.js";
import { saveNotification } from "../services/notificationService.js";

/**
 * Cierra el servicio y la publicación si ambas partes ya confirmaron.
 * El updateMany condicional hace que solo una petición lo cierre aunque las
 * dos confirmaciones lleguen al mismo tiempo. Devuelve true si esta lo cerró.
 */
async function completeIfBothConfirmed(serviceId, postId) {
  return prisma.$transaction(async (tx) => {
    const { count } = await tx.service.updateMany({
      where: {
        id: serviceId,
        status: "in_progress",
        workerCompletionRequest: true,
        clientCompletionRequest: true,
      },
      data: { status: "completed", endDate: new Date() },
    });
    if (count === 0) return false;
    await tx.post.update({ where: { id: postId }, data: { status: "finished" } });
    return true;
  });
}

// El trabajo se cierra cuando confirman las dos partes, en cualquier orden:
// el trabajador manda { applicationId } y el cliente (dueño) manda { postId }.
export const finishJob = async (req, res) => {
  const { postId, applicationId } = req.body;

  if (!postId && !applicationId) {
    return res.status(400).json({ message: "At least one ID is required to finish." });
  }

  try {
    let application;
    let asWorker;

    if (applicationId) {
      application = await prisma.application.findUnique({
        where: { id: applicationId },
        include: { post: true, service: true },
      });
      if (!application) {
        return res.status(404).json({ message: "Application not found." });
      }
      if (application.workerId !== req.user.id) {
        return res.status(403).json({ message: "Only the assigned worker can mark the job as done." });
      }
      if (application.status !== "accepted") {
        return res.status(409).json({ message: "Only an accepted application can be marked as done." });
      }
      asWorker = true;
    } else {
      const post = await prisma.post.findUnique({ where: { id: postId }, select: { clientId: true } });
      if (!post) {
        return res.status(404).json({ message: "Post not found." });
      }
      if (post.clientId !== req.user.id) {
        return res.status(403).json({ message: "Only the owner of the post can confirm the job is finished." });
      }
      application = await prisma.application.findFirst({
        where: { postId, status: "accepted" },
        include: { post: true, service: true },
      });
      asWorker = false;
    }

    if (!application?.service) {
      return res.status(404).json({ message: "No active service found." });
    }
    if (application.service.status !== "in_progress") {
      return res.status(409).json({ message: "Service is already finished or cancelled." });
    }

    await prisma.service.update({
      where: { id: application.service.id },
      data: asWorker ? { workerCompletionRequest: true } : { clientCompletionRequest: true },
    });

    const { post } = application;
    const completed = await completeIfBothConfirmed(application.service.id, post.id);
    const otherUserId = asWorker ? post.clientId : application.workerId;

    if (completed) {
      await saveNotification(
        otherUserId,
        "job_completed",
        "Trabajo finalizado",
        `El trabajo "${post.title}" se completó con éxito. ¡No olvides dejar una reseña!`,
        {}
      );
      return res.status(200).json({ message: "Post and service finished.", completed: true });
    }

    await saveNotification(
      otherUserId,
      "completion_confirmation",
      "Confirmación de finalización pendiente",
      asWorker
        ? `El trabajador marcó "${post.title}" como terminado. Revisa el resultado y confirma si estás de acuerdo.`
        : `El cliente confirmó que "${post.title}" está terminado. Confirma tu parte para cerrar el proceso.`,
      {}
    );
    return res.status(200).json({ message: "Waiting for the other party to confirm.", completed: false });
  } catch (e) {
    console.error("Error in finishJob:", e);
    return res.status(500).json({ message: "Error finishing the job." });
  }
};


// El trabajador cancela un trabajo ya aceptado (antes de que alguno lo marque
// como terminado). El servicio queda cancelado, la postulación pasa a
// 'withdrawn' y la publicación vuelve a 'pending' para que el cliente pueda
// elegir a otro trabajador.
export const cancelJob = async (req, res) => {
  const { applicationId } = req.body;

  if (!applicationId) {
    return res.status(400).json({ message: "applicationId is required." });
  }

  try {
    const application = await prisma.application.findUnique({
      where: { id: applicationId },
      include: { post: true, service: true },
    });

    if (!application) {
      return res.status(404).json({ message: "Application not found." });
    }
    if (application.workerId !== req.user.id) {
      return res.status(403).json({ message: "Only the worker can cancel this job." });
    }
    if (!application.service || application.service.status !== "in_progress") {
      return res.status(409).json({ message: "There is no job in progress to cancel." });
    }
    if (application.service.workerCompletionRequest || application.service.clientCompletionRequest) {
      return res.status(409).json({ message: "The job was already marked as finished by one of the parties." });
    }

    await prisma.$transaction([
      prisma.service.update({
        where: { id: application.service.id },
        data: { status: "cancelled", endDate: new Date() },
      }),
      prisma.application.update({
        where: { id: applicationId },
        data: { status: "withdrawn" },
      }),
      prisma.post.update({
        where: { id: application.postId },
        data: { status: "pending" },
      }),
    ]);

    await saveNotification(
      application.post.clientId,
      "job_cancelled",
      "Trabajo cancelado",
      `El trabajador canceló "${application.post.title}". Tu publicación vuelve a estar disponible.`,
      { postId: application.postId.toString() }
    );

    return res.status(200).json({ message: "Job cancelled." });
  } catch (e) {
    console.error("Error in cancelJob:", e);
    return res.status(500).json({ message: "Error cancelling the job." });
  }
};
