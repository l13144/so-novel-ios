# 适配 Render / Koyeb 等 PaaS：动态监听平台注入的 $PORT
FROM --platform=linux/amd64 ghcr.io/freeok/sonovel:latest

USER root
RUN printf '%s\n' \
  '#!/bin/sh' \
  'PORT="${PORT:-10000}"' \
  'printf "[web]\nport = %s\n" "$PORT" > /tmp/sonovel-render.ini' \
  'exec java $JAVA_OPTS -Dmode=web -Dconfig.file=/tmp/sonovel-render.ini -XX:+UseZGC -XX:+ZGenerational -Xmx320m -Dfile.encoding=UTF-8 -Duser.timezone=GMT+08 -jar /sonovel/app.jar' \
  > /usr/local/bin/sonovel-start.sh && chmod +x /usr/local/bin/sonovel-start.sh

EXPOSE 10000
ENTRYPOINT ["/usr/local/bin/sonovel-start.sh"]
