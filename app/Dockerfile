FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# 패키지 목록 갱신
# libzstd1 보안 취약점 패치
# RDS TLS 연결에 필요한 인증서 설치
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       --only-upgrade libzstd1 \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl \
    && curl --fail --silent --show-error --location \
       https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem \
       --output /etc/ssl/certs/rds-global-bundle.pem \
    && chmod 644 /etc/ssl/certs/rds-global-bundle.pem \
    && apt-get purge -y curl \
    && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

# Non-root 사용자 생성
RUN groupadd --gid 10001 appgroup \
    && useradd --uid 10001 \
       --gid appgroup \
       --no-create-home appuser

# Python 의존성 설치
COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt

# 애플리케이션 코드 복사
COPY --chown=10001:10001 app.py .

# Root 사용자 실행 방지
USER 10001:10001

EXPOSE 8080

CMD ["gunicorn", \
     "--bind", "0.0.0.0:8080", \
     "--workers", "2", \
     "--threads", "2", \
     "--timeout", "30", \
     "--access-logfile", "-", \
     "--error-logfile", "-", \
     "app:app"]
