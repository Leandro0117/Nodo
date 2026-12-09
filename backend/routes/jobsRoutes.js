import {Router} from 'express';
import {
    finishJob,
} from '../controllers/jobController.js';
import { requireAuth } from '../utils/auth.js';

const jobRouter = Router ();

jobRouter.put('/api/finishJob', requireAuth, finishJob);

export default jobRouter;
