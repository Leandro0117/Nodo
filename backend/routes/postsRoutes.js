import {Router} from 'express';
import {
    getPosts,
    getPostsForWorker,
    getPost,
    getPostsByUserId,
    createPost,
    deletePost,
    updatePost,
    addPostPhotos
} from '../controllers/postController.js';
import { requireAuth, requireSelf } from '../utils/auth.js';

const postRouter = Router ();

postRouter.get('/api/posts', requireAuth, getPosts);
postRouter.get('/api/postsForWorker/:workerId', requireAuth, requireSelf('workerId'), getPostsForWorker);
postRouter.get('/api/post/:id', requireAuth, getPost);
postRouter.get('/api/postsByUserId/:id', requireAuth, requireSelf(), getPostsByUserId);
// El dueño es siempre el usuario de la sesión; editar, borrar y agregar
// fotos lo comprueba el controlador.
postRouter.post('/api/post', requireAuth, createPost);
postRouter.delete('/api/post/:id', requireAuth, deletePost);
postRouter.put('/api/post/:id', requireAuth, updatePost);
postRouter.post('/api/postPhotos/:id', requireAuth, addPostPhotos);

export default postRouter;
