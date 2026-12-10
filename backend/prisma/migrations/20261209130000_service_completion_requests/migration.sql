-- El trabajo se cierra cuando el trabajador y el cliente confirman, en cualquier orden.
ALTER TABLE "service" ADD COLUMN "worker_completion_request" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "service" ADD COLUMN "client_completion_request" BOOLEAN NOT NULL DEFAULT false;
