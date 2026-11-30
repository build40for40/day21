# Built by `lk agent deploy` from this folder. The workspace lockfile lives at
# the repo root, outside this build context, so the install here resolves
# from package.json alone.
FROM node:24-slim
RUN apt-get update -qq && apt-get install --no-install-recommends -y ca-certificates && rm -rf /var/lib/apt/lists/*
RUN npm install -g pnpm@12
RUN useradd --create-home --shell /usr/sbin/nologin appuser
WORKDIR /app
COPY package.json ./
RUN pnpm install --prod --ignore-workspace --config.dangerouslyAllowAllBuilds=true
COPY src ./src
COPY sounds ./sounds
RUN chown -R appuser:appuser /app
USER appuser
ENV NODE_ENV=production
CMD ["pnpm", "start"]
