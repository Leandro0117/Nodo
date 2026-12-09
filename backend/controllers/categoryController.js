import { prisma } from "../database/prisma.js";

// ===== General categories (selected by workers) =====

export const getGeneralCategories = async (req, res) => {
  try {
    const categories = await prisma.generalCategory.findMany();
    res.json(categories);
  } catch (error) {
    res.status(500).json({ message: "Internal server error", error: error.message });
  }
};

export const getGeneralCategory = async (req, res) => {
  try {
    const category = await prisma.generalCategory.findUnique({ where: { id: Number(req.params.id) } });
    if (!category) {
      return res.status(404).json({ message: "No records found" });
    }
    res.json(category);
  } catch (error) {
    res.status(500).json({ message: "Internal server error", error: error.message });
  }
};

export const getSpecificCategories = async (req, res) => {
  try {
    const categories = await prisma.specificCategory.findMany();
    res.json(categories);
  } catch (error) {
    res.status(500).json({ message: "Internal server error", error: error.message });
  }
};

export const getSpecificCategory = async (req, res) => {
  try {
    const category = await prisma.specificCategory.findUnique({ where: { id: Number(req.params.id) } });
    if (!category) {
      return res.status(404).json({ message: "No records found" });
    }
    res.json(category);
  } catch (error) {
    res.status(500).json({ message: "Internal server error", error: error.message });
  }
};

// A specific category must be created linked to at least one general
// category, otherwise it will never be matched to any worker.
export const createWorkerCategory = async (req, res) => {
  const workerId = req.user.id;
  const { generalCategoryIds } = req.body;

  if (!req.user.isWorker) {
    return res.status(403).json({ message: "Only workers can have categories." });
  }
  if (!Array.isArray(generalCategoryIds) || generalCategoryIds.length === 0) {
    return res.status(400).json({
      message: "A generalCategoryIds array with at least one element is required.",
    });
  }

  try {
    await prisma.workerCategory.createMany({
      data: generalCategoryIds.map((generalCategoryId) => ({
        workerId,
        generalCategoryId: Number(generalCategoryId),
      })),
      skipDuplicates: true,
    });

    res.status(200).json({
      message: "Categories assigned to worker successfully.",
      data: { workerId, generalCategoryIds },
    });
  } catch (error) {
    console.error("Error registering worker_category:", error.message);
    res.status(500).json({
      message: "Error registering worker categories.",
    });
  }
};
