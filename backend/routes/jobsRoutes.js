import {Router} from 'express';
import {
    finishJob,
    cancelJob,
} from '../controllers/jobController.js';

const jobRouter = Router ();

jobRouter.put('/api/finishJob', finishJob);
jobRouter.put('/api/cancelJob', cancelJob);

export default jobRouter;
