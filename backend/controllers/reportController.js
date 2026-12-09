import { prisma } from "../database/prisma.js";

// A user can only report the same post once (unique constraint in the database).
// Consultar los reportes queda para cuando exista un panel de moderación.
export const createReport = async (req, res) => {
  try {
    const userId = req.user.id;
    const { postId, reason } = req.body;

    if (!postId || !reason) {
      return res.status(400).json({ message: "Missing required fields." });
    }

    const post = await prisma.post.findUnique({ where: { id: postId } });
    if (!post) {
      return res.status(404).json({ message: "Post does not exist." });
    }

    const report = await prisma.report.create({
      data: { postId, userId, reason },
    });

    res.status(201).json({ ...report, message: "Report created successfully" });
  } catch (error) {
    if (error.code === "P2002") {
      return res.status(409).json({ message: "You already reported this post." });
    }
    console.error(error);
    res.status(500).json({ message: "Internal server error" });
  }
};
