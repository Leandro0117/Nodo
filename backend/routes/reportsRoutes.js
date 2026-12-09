import {Router} from 'express';
import { createReport } from '../controllers/reportController.js';
import { requireAuth } from '../utils/auth.js';

const reportRouter = Router ();

reportRouter.post('/api/report', requireAuth, createReport);

export default reportRouter;
