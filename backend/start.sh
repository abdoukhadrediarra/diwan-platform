#!/bin/sh
# Start command of the container (backend/Dockerfile): the database steps of build.sh, then the server.
# Each step is safe to repeat, so it runs on every start.
set -e

python manage.py migrate --no-input           # create or update the tables
python manage.py seed_diwans                   # every diwan and book with its titles and figures
python manage.py seed_appearances              # the recent poems found in each ancient diwan
python manage.py ensure_superuser              # only if the DJANGO_SUPERUSER_* variables are set

# search by photo waits up to INFERENCE_TIMEOUT for the reader: gunicorn's default 30 s would cut it,
# and threads keep the rest of the API answering meanwhile
exec gunicorn config.wsgi:application --bind "0.0.0.0:${PORT:-8000}" --workers 2 --threads 4 --timeout 200
