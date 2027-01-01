#!/bin/bash
# 容器入口：起虚拟屏幕 → 窗口管理器 → VNC → noVNC → 启动 GUI
set -e

DISPLAY_NUM="${DISPLAY#:}"
VNC_PORT="${VNC_PORT:-5900}"
NOVNC_PORT="${NOVNC_PORT:-6080}"

log() { echo "[start-gui] $*"; }

mkdir -p /tmp/.X11-unix /config

# ---------- 1. 虚拟屏幕 ----------
if [ -e "/tmp/.X11-unix/X${DISPLAY_NUM}" ]; then
  log "reuse X display ${DISPLAY}"
else
  log "start Xvfb ${DISPLAY} ${SCREEN}"
  Xvfb "$DISPLAY" -screen 0 "$SCREEN" -ac +extension GLX +extension RANDR -noreset >/tmp/xvfb.log 2>&1 &
  for _ in $(seq 1 60); do
    [ -S "/tmp/.X11-unix/X${DISPLAY_NUM}" ] && break
    sleep 0.2
  done
fi

# ---------- 2. 轻量窗口管理器 ----------
log "start openbox"
openbox >/tmp/openbox.log 2>&1 &

# ---------- 3. VNC 服务 ----------
if [ "${ENABLE_VNC:-1}" = "1" ]; then
  VNC_ARGS=(-display "$DISPLAY" -forever -shared -rfbport "$VNC_PORT" -noxdamage -repeat)
  if [ -n "${VNC_PASSWORD:-}" ]; then
    mkdir -p /tmp/vnc
    x11vnc -storepasswd "$VNC_PASSWORD" /tmp/vnc/pass >/dev/null 2>&1
    VNC_ARGS+=(-rfbauth /tmp/vnc/pass)
    log "x11vnc with password on ${VNC_PORT}"
  else
    VNC_ARGS+=(-nopw)
    log "x11vnc on ${VNC_PORT} without password, set VNC_PASSWORD for safety"
  fi
  x11vnc "${VNC_ARGS[@]}" >/tmp/x11vnc.log 2>&1 &
  sleep 1
  if ! pgrep -f "x11vnc -display" >/dev/null 2>&1; then
    log "WARNING: x11vnc failed to start, port ${VNC_PORT} may be in use; see /tmp/x11vnc.log"
    tail -n 5 /tmp/x11vnc.log 2>/dev/null | sed 's/^/  | /'
  fi

  # ---------- 4. noVNC 网页端 ----------
  if [ "${ENABLE_NOVNC:-1}" = "1" ]; then
    log "noVNC on 0.0.0.0:${NOVNC_PORT} -> 127.0.0.1:${VNC_PORT}"
    websockify --web=/usr/share/novnc "$NOVNC_PORT" "127.0.0.1:${VNC_PORT}" >/tmp/novnc.log 2>&1 &
    sleep 1
    if ! pgrep -f "websockify" >/dev/null 2>&1; then
      log "WARNING: websockify failed to start, port ${NOVNC_PORT} may be in use; see /tmp/novnc.log"
      tail -n 5 /tmp/novnc.log 2>/dev/null | sed 's/^/  | /'
    fi
  fi
fi

# ---------- 5. 以指定 UID/GID 运行 GUI ----------
RUN_AS=()
if [ "${PUID:-0}" != "0" ] || [ "${PGID:-0}" != "0" ]; then
  PUID="${PUID:-1000}"; PGID="${PGID:-1000}"
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" app
  getent passwd "$PUID" >/dev/null || useradd -u "$PUID" -g "$PGID" -M -s /bin/bash app
  export XDG_RUNTIME_DIR="/tmp/runtime-${PUID}"
  mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
  chown -R "$PUID:$PGID" /config 2>/dev/null || true
  chown "$PUID:$PGID" "$XDG_RUNTIME_DIR" 2>/dev/null || true
  RUN_AS=(setpriv --reuid="$PUID" --regid="$PGID" --clear-groups)
  log "GUI runs as uid=${PUID} gid=${PGID}"
fi

cd /opt/psviethoa/app
log "start PSVIETHOA FPKG Builder"
exec "${RUN_AS[@]}" /opt/psviethoa/app/PsViethoa.FpkgBuilder.App "$@"
