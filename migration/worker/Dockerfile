FROM postgres:16-bookworm

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PATH="/opt/venv/bin:${PATH}"

# PostgreSQL Client 및 Python 실행 환경
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       python3 \
       python3-venv \
       ca-certificates \
       curl \
    && rm -rf /var/lib/apt/lists/*

# RDS TLS 인증서 설치
RUN curl -fsSL \
    https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem \
    -o /etc/ssl/certs/rds-global-bundle.pem \
    && chmod 644 /etc/ssl/certs/rds-global-bundle.pem

# Python 가상 환경 및 AWS SDK 설치
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install \
       --no-cache-dir boto3==1.40.45

# Root 권한으로 Worker를 실행하지 않음
RUN groupadd --gid 10001 worker \
    && useradd \
       --uid 10001 \
       --gid 10001 \
       --no-create-home \
       --shell /usr/sbin/nologin \
       worker

WORKDIR /worker

# 기존 기능을 유지하고 Export 기능 추가
COPY --chown=10001:10001 \
    restore.py \
    verify.py \
    baseline.sql \
    setup_app_user.py \
    export.py \
    ./

USER 10001:10001

ENTRYPOINT ["python3"]

CMD ["/worker/restore.py"]
