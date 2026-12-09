import {Router} from 'express';
import {
    getUser,
    createUser,
    checkAvailability,
    deactivateUser,
    updateUser,
    activateWorker,
    login,
    resetPassword,
} from '../controllers/userController.js';
import { requireAuth, requireSelf } from '../utils/auth.js';

const userRouter = Router ();

// Públicas: todavía no hay sesión.
userRouter.post('/api/login', login);
userRouter.post('/api/user', createUser);
// Antes de enviar el SMS del registro. POST para no poner datos personales en la URL.
userRouter.post('/api/user/availability', checkAvailability);
userRouter.post('/api/resetPassword', resetPassword);

userRouter.get('/api/user/:id', requireAuth, getUser);
userRouter.put('/api/user/:id', requireAuth, requireSelf(), updateUser);
userRouter.post('/api/user/:id/deactivate', requireAuth, requireSelf(), deactivateUser);
userRouter.post('/api/activateWorker/:id', requireAuth, requireSelf(), activateWorker);

export default userRouter;
