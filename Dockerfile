# syntax=docker/dockerfile:1
# PSVIETHOA FPKG Builder 4.x —— 带图形界面的容器（Xvfb + x11vnc + noVNC）
FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG FPKG_VERSION=4.0.1

ENV LANG=zh_CN.UTF-8 \
    LC_ALL=zh_CN.UTF-8 \
    TZ=Asia/Shanghai \
    DISPLAY=:1 \
    SCREEN=1920x1080x24 \
    LIBGL_ALWAYS_SOFTWARE=1 \
    FPKG_LANG=zh \
    HOME=/config \
    XDG_CONFIG_HOME=/config/.config \
    XDG_CACHE_HOME=/config/.cache

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl tar tini tzdata locales \
        xvfb x11vnc novnc websockify openbox x11-utils \
        libx11-6 libxext6 libxrandr2 libxi6 libxcursor1 libxinerama1 \
        libxfixes3 libxrender1 libsm6 libice6 \
        libgl1 libegl1 libglx-mesa0 libgl1-mesa-dri libglu1-mesa \
        libicu74 zlib1g \
        fontconfig fonts-dejavu-core fonts-noto-cjk \
    && sed -i 's/^# *zh_CN.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/' /etc/locale.gen \
    && locale-gen \
    && ln -sf /usr/share/novnc/vnc.html /usr/share/novnc/index.html \
    && rm -rf /var/lib/apt/lists/*

COPY . /ctx
RUN set -eux; \
    case "${TARGETARCH:-amd64}" in \
      amd64|"") ARCH=x64 ;; \
      arm64)    ARCH=arm64 ;; \
      *) echo "unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    TAR=$(ls /ctx/PSVIETHOA-FPKG-Builder-*-Linux-${ARCH}.tar.gz 2>/dev/null | head -n1 || true); \
    if [ -z "$TAR" ]; then \
        TAR=/tmp/pkg.tar.gz; \
        curl -fL --retry 5 --retry-delay 3 \
          "https://github.com/thanhsondev/PSVIETHOA-FPKG-Builder/releases/download/v${FPKG_VERSION}/PSVIETHOA-FPKG-Builder-${FPKG_VERSION}-Linux-${ARCH}.tar.gz" \
          -o "$TAR"; \
    fi; \
    mkdir -p /opt/psviethoa; \
    tar xzf "$TAR" -C /opt/psviethoa; \
    rm -rf /ctx "$TAR"; \
    chmod +x /opt/psviethoa/app/PsViethoa.FpkgBuilder.App /opt/psviethoa/fpkg-cli/fpkg-cli; \
    mkdir -p /config /games /output

COPY start-gui.sh /usr/local/bin/start-gui.sh
RUN chmod +x /usr/local/bin/start-gui.sh

EXPOSE 6080 5900
VOLUME ["/config", "/games", "/output"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/start-gui.sh"]
