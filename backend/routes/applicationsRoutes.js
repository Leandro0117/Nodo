import {Router} from 'express';
import {
    apply,
    getApplication,
    getApplicationsByUserId,
    getApplicationsByPostId,
    updateApplication,
    deleteApplication
} from '../controllers/applicationController.js';
import { requireAuth, requireSelf } from '../utils/auth.js';

const applicationRouter = Router ();

// Los permisos por postulación (dueño de la publicación o trabajador) los
// comprueba el controlador.
applicationRouter.post('/api/apply', requireAuth, apply);
applicationRouter.get('/api/application/:id', requireAuth, getApplication);
applicationRouter.get('/api/applicationsByUserId/:id', requireAuth, requireSelf(), getApplicationsByUserId);
applicationRouter.get('/api/applicationsByPostId/:id', requireAuth, getApplicationsByPostId);
applicationRouter.put('/api/application/:id', requireAuth, updateApplication);
applicationRouter.delete('/api/application/:id', requireAuth, deleteApplication);

export default applicationRouter;
