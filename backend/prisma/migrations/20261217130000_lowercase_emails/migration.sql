-- Pasa a minúsculas los correos existentes: el backend ahora los guarda así.
-- Se salta los que chocarían con otra cuenta que solo difiere en mayúsculas;
-- esos quedan como están y hay que resolverlos a mano. El login y el registro
-- buscan sin distinguir mayúsculas, así que siguen funcionando igual.
UPDATE "app_user" AS u
SET "email" = lower(u."email")
WHERE u."email" <> lower(u."email")
  AND NOT EXISTS (
    SELECT 1 FROM "app_user" AS o
    WHERE o."id" <> u."id" AND lower(o."email") = lower(u."email")
  );
