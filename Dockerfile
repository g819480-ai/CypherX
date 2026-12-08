
FROM node:22-bookworm-slim

# Working directory
WORKDIR /app

# Install media dependencies
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ffmpeg \
       imagemagick \
       webp \
       ca-certificates \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm install && npm cache clean --force

# Copy bot source
COPY . .

# Production environment
ENV NODE_ENV=production

EXPOSE 3000

CMD ["npm", "start"]
