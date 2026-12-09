import {Router} from 'express';
import {
    getGeneralCategories,
    getGeneralCategory,
    getSpecificCategories,
    getSpecificCategory,
    createWorkerCategory
} from '../controllers/categoryController.js';
import { requireAuth } from '../utils/auth.js';

const categoryRouter = Router ();

// Catálogo público: el registro lo necesita antes de que haya sesión. Crear
// categorías queda para un panel de administración (por ahora, el seed).
categoryRouter.get('/api/generalCategories', getGeneralCategories);
categoryRouter.get('/api/generalCategory/:id', getGeneralCategory);
categoryRouter.get('/api/specificCategories', getSpecificCategories);
categoryRouter.get('/api/specificCategory/:id', getSpecificCategory);

categoryRouter.post('/api/workerCategory', requireAuth, createWorkerCategory);

export default categoryRouter;
