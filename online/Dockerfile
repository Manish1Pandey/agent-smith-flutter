FROM python:3.13-slim

ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1

# A user without special rights. If someone breaks into the app, they are not root.
RUN useradd --system --no-create-home --uid 10001 agent

WORKDIR /srv

# The packages come before the code. When only the code changes, this slow step is taken from the cache.
COPY requirements.txt .
RUN pip install --no-cache-dir --disable-pip-version-check -r requirements.txt

COPY *.py ./
COPY page ./page

USER agent
EXPOSE 8000

# A hosting service chooses the port and says it in PORT. 0.0.0.0 means: also accept requests from outside the container.
CMD ["sh", "-c", "exec uvicorn app:create --factory --host 0.0.0.0 --port ${PORT:-8000} --timeout-graceful-shutdown 20"]
