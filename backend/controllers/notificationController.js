import redis from '../database/redisClient.js';

// Las notificaciones las crea el propio backend (services/notificationService.js);
// por la API solo se leen, y cada quien las suyas.
export async function getNotificationsByUserId(req, res) {
  const redisKey = `notifications:${req.user.id}`;

  try {
    const notifications = await redis.lRange(redisKey, 0, -1);
    const result = notifications.map(n => JSON.parse(n));
    return res.status(200).json(result);
  } catch (error) {
    console.error('Error fetching notifications:', error);
    return res.status(500).json({ error: 'Internal server error' });
  }
}
