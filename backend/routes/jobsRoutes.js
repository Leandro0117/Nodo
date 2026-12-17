import {Router} from 'express';
import {
    finishJob,
    cancelJob,
} from '../controllers/jobController.js';
import { requireAuth } from '../utils/auth.js';

const jobRouter = Router ();

jobRouter.put('/api/finishJob', requireAuth, finishJob);
jobRouter.put('/api/cancelJob', requireAuth, cancelJob);

export default jobRouter;
