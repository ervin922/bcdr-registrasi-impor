FROM python:3.12-slim
WORKDIR /srv/registrasi
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 DB_HOST=haproxy DB_PORT=5432
COPY requirements.txt ./
RUN python -m pip install --no-cache-dir -r requirements.txt
COPY app.py ./
COPY templates/index.html ./templates/index.html
USER 10001:10001
EXPOSE 5000
CMD ["waitress-serve", "--listen=0.0.0.0:5000", "--threads=4", "app:app"]
