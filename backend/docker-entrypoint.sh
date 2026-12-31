#!/bin/sh
set -e

npx --no-install prisma migrate deploy
node dist/prisma/bootstrap-seed.js
exec npm run start:prod

