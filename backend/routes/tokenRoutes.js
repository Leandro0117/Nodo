import {Router} from 'express';
import {
    saveToken,
    deleteToken,
} from '../controllers/tokenController.js';
import { requireAuth } from '../utils/auth.js';

const tokenRouter = Router ();

// Siempre el token push del usuario de la sesión.
tokenRouter.post('/api/token', requireAuth, saveToken);
tokenRouter.delete('/api/token', requireAuth, deleteToken);

export default tokenRouter;
