import redis from '../database/redisClient.js';

// Las notificaciones las crea el propio backend (services/notificationService.js);
// por la API solo se leen, y cada quien las suyas. Si Redis no está disponible
// se devuelve una lista vacía para no romper la pantalla de la app.
export async function getNotificationsByUserId(req, res) {
  if (!redis.isOpen) {
    return res.status(200).json([]);
  }

  try {
    const notifications = await redis.lRange(`notifications:${req.user.id}`, 0, -1);
    return res.status(200).json(notifications.map(n => JSON.parse(n)));
  } catch (error) {
    console.error('Error fetching notifications:', error.message);
    return res.status(200).json([]);
  }
}
