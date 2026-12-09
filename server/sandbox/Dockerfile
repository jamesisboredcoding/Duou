# Where Duou's bash commands run. The server execs into it as one Linux user per account.
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash ca-certificates curl wget jq git python3 python3-pip python3-venv nodejs \
      unzip xz-utils file procps netcat-openbsd less \
    && rm -rf /var/lib/apt/lists/*
# Lets each user `pip install --user` without a venv.
ENV PIP_BREAK_SYSTEM_PACKAGES=1
# A real browser for sites that need JavaScript, logins or checkouts. Shared by every user, so it lives outside the homes.
ENV PLAYWRIGHT_BROWSERS_PATH=/opt/playwright
RUN apt-get update && apt-get install -y --no-install-recommends libatomic1 \
    && python3 -m pip install --no-cache-dir playwright \
    && python3 -m playwright install --with-deps chromium \
    && chmod -R a+rX /opt/playwright \
    && rm -rf /var/lib/apt/lists/*
CMD ["sleep", "infinity"]
