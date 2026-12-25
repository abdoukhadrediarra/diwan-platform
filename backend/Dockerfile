# The Django API as a container (Azure Container Apps, see docs/hosting.md).
# Build from the backend/ folder:  docker build --platform linux/amd64 -t <registry>/diwan-api:<tag> .
FROM python:3.12-slim

# WeasyPrint (poem PDFs) needs Pango; the fonts it uses are in apps/exports/static/exports/fonts
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpango-1.0-0 libpangoft2-1.0-0 libharfbuzz-subset0 fontconfig \
    && rm -rf /var/lib/apt/lists/*

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PORT=8000
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
# the admin's CSS/JS, hashed for WhiteNoise (no database needed for this step)
RUN DJANGO_DEBUG=0 DATABASE_URL=sqlite:////tmp/build.sqlite3 CORPUS_AUTO_EXPORT=0 \
    python manage.py collectstatic --no-input

RUN useradd --create-home diwan && chown -R diwan /app
USER diwan

EXPOSE 8000
CMD ["sh", "start.sh"]
