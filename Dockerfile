# UnityFlexML (IROS 2020) -- headless replication of the prebuilt Windows player
#
# The repository ships a Unity 2019.3 project (needs the licensed Unity Editor on
# Windows, NVIDIA FleX Windows-only plugins) plus a prebuilt 64-bit Windows player
# (UnityFlexML/dvrk-xr.exe + dvrk-xr_Data, FleX D3D11 backend, ML-Agents brain).
# This image runs that player under Wine + DXVK (D3D11 -> Vulkan on the NVIDIA GPU)
# inside Xvfb, for a fixed time, and checks the Unity player log.
#
# Build:
#   docker build --progress=plain -t osrr/altairlab__unityflexml:demo .
# Run (GPU + Vulkan required):
#   docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all \
#       --name osrr_unityflexml -v $PWD/out:/out osrr/altairlab__unityflexml:demo
# Env: DEMO_SECONDS (default 120), PLAYER_DIR (/app/player or /app/player_build)
FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture i386 && apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates wget gnupg2 xvfb x11-utils imagemagick xauth \
        libvulkan1 libvulkan1:i386 vulkan-tools libgl1 libegl1 cabextract \
    && mkdir -pm755 /etc/apt/keyrings \
    && wget -qO /etc/apt/keyrings/winehq-archive.key https://dl.winehq.org/wine-builds/winehq.key \
    && wget -qNP /etc/apt/sources.list.d/ https://dl.winehq.org/wine-builds/ubuntu/dists/jammy/winehq-jammy.sources \
    && apt-get update && apt-get install -y --install-recommends winehq-stable \
    && rm -rf /var/lib/apt/lists/*
# NVIDIA Vulkan ICD (the container toolkit mounts libGLX_nvidia but not always the json)
RUN mkdir -p /etc/vulkan/icd.d && printf '{"file_format_version":"1.0.0","ICD":{"library_path":"libGLX_nvidia.so.0","api_version":"1.3"}}\n' > /etc/vulkan/icd.d/nvidia_icd.json
ARG DXVK_VERSION=2.3.1
RUN wget -q https://github.com/doitsujin/dxvk/releases/download/v${DXVK_VERSION}/dxvk-${DXVK_VERSION}.tar.gz -O /tmp/dxvk.tgz \
    && tar -xzf /tmp/dxvk.tgz -C /opt && rm /tmp/dxvk.tgz && ln -s /opt/dxvk-${DXVK_VERSION} /opt/dxvk
ENV WINEPREFIX=/root/.wine WINEARCH=win64 WINEDEBUG=-all
RUN WINEDLLOVERRIDES="mscoree,mshtml=" xvfb-run -a wineboot --init && wineserver -w \
    && cp /opt/dxvk/x64/*.dll $WINEPREFIX/drive_c/windows/system32/ \
    && cp /opt/dxvk/x32/*.dll $WINEPREFIX/drive_c/windows/syswow64/
ENV WINEDLLOVERRIDES="d3d11,d3d10core,dxgi,d3d9=n,b" DXVK_LOG_LEVEL=info
# the two prebuilt Windows players shipped in the repo
COPY UnityFlexML/dvrk-xr.exe UnityFlexML/UnityPlayer.dll UnityFlexML/UnityCrashHandler64.exe /app/player/
COPY UnityFlexML/dvrk-xr_Data /app/player/dvrk-xr_Data
COPY UnityFlexML/MonoBleedingEdge /app/player/MonoBleedingEdge
COPY UnityFlexML/build /app/player_build
COPY docker/run_demo.sh /app/run_demo.sh
RUN chmod +x /app/run_demo.sh
ENV PLAYER_DIR=/app/player DEMO_SECONDS=120
CMD ["/app/run_demo.sh"]
