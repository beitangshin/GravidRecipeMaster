# Build the React frontend, then run the FastAPI backend, which serves
# both the compiled frontend and the /api/* routes as one service.
#
# Build from the repo root:
#   docker build -f web/Dockerfile -t gravidrecipemaster-web .
# Run:
#   docker run -p 8000:8000 -e OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY=sk-... gravidrecipemaster-web

FROM node:20-slim AS frontend-build
WORKDIR /app/web/frontend
COPY web/frontend/package*.json ./
RUN npm install
COPY web/frontend/ ./
RUN npm run build

FROM python:3.12-slim
WORKDIR /app

COPY web/backend/requirements.txt web/backend/requirements.txt
RUN pip install --no-cache-dir -r web/backend/requirements.txt

COPY web/backend/ web/backend/
COPY --from=frontend-build /app/web/frontend/dist web/frontend/dist

# Read-only source data the backend queries at runtime. Baked into the image
# for now (until RECIPE_DB_URL / object storage is set up on Render) - see
# app/main.py's startup download logic, which is a no-op as long as this
# file is already present, so both paths keep working.
COPY data/pregnancy_recipe_database.sqlite data/pregnancy_recipe_database.sqlite
COPY data/guidelines/guidelines.sqlite data/guidelines/guidelines.sqlite

ENV PYTHONUNBUFFERED=1
WORKDIR /app/web/backend
EXPOSE 8000
CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
