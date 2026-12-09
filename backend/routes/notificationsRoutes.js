import express from 'express';
import { getNotificationsByUserId } from '../controllers/notificationController.js';
import { requireAuth, requireSelf } from '../utils/auth.js';

const notificationRouter = express.Router();

notificationRouter.get('/api/notificationsByUserId/:userId', requireAuth, requireSelf('userId'), getNotificationsByUserId);

export default notificationRouter;
