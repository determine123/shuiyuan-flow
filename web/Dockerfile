# 源流 · 手机端同源代理与 PWA 静态服务
FROM node:20-alpine

WORKDIR /app
COPY package.json server.mjs ./
COPY index.html styles.css app.js api.js data.js sw.js manifest.webmanifest icon.svg ./
COPY icons ./icons

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=4173
EXPOSE 4173

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||4173)+'/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

CMD ["node", "server.mjs"]
