# Imagen del portal de trazabilidad (nube-app01). Sin secretos: todo llega por variables de entorno.
FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd -r -u 10001 portal
COPY portal.py .
USER portal
EXPOSE 8000
# Procesos con WEB_CONCURRENCY (gunicorn): 2 en la nube (B1s, 1 GiB); 1 en ctl01, donde la RAM es justa.
ENV WEB_CONCURRENCY=2
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--threads", "4", "--access-logfile", "-", "portal:app"]
HEALTHCHECK --interval=30s --timeout=5s CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8000/salud')"
