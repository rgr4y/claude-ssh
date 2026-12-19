FROM ubuntu:26.04
LABEL maintainer="Rob Vella <me@robvella.com>"

ARG MY_USER=rob
ENV MY_USER=${MY_USER}

ENV DEBIAN_FRONTEND=noninteractive

# Configure apt to keep packages in the cache for BuildKit mounts
RUN rm -f /etc/apt/apt.conf.d/docker-clean; \
    echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' > /etc/apt/apt.conf.d/keep-cache; \
    rm -rf /var/lib/apt/lists/*

# ---- Base packages ----
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
    openssh-server sudo vim-nox git bash zsh locales \
    curl gnupg2 software-properties-common \
    apt-transport-https ca-certificates \
    procps htop iftop iotop btop tree screen genisoimage \
    rsync rclone dialog util-linux toilet figlet \
    command-not-found dnsutils iputils-ping iproute2 net-tools \
    pigz netcat-openbsd ncat nmap \
    less jq ripgrep fzf fd-find tcpdump lsof unzip wget pv aria2 \
    tini file atop m4 iperf3 podman \
    php gh eza \
    wireguard wireguard-tools \
    && apt-get autoremove -y \
    && locale-gen en_US.UTF-8

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

RUN yes | unminimize || true

# Dotfiles (root)
RUN curl -sS lolf.art/ing | bash

# ---- Docker CLI tools (no daemon) ----
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    set -eux; \
    install -m 0755 -d /etc/apt/keyrings; \
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg; \
    chmod a+r /etc/apt/keyrings/docker.gpg; \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" \
        > /etc/apt/sources.list.d/docker.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends docker-ce-cli docker-compose-plugin docker-buildx-plugin

# ---- Google Chrome stable + chromedriver ----
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    set -eux; \
    install -m 0755 -d /etc/apt/keyrings; \
    curl -fsSL https://dl-ssl.google.com/linux/linux_signing_key.pub | gpg --dearmor -o /etc/apt/keyrings/google.gpg; \
    chmod a+r /etc/apt/keyrings/google.gpg; \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/google.gpg] http://dl.google.com/linux/chrome/deb/ stable main" > /etc/apt/sources.list.d/google-chrome.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends google-chrome-stable chromedriver || true

# ---- Create user ----
RUN set -eux; \
    if id -u ubuntu >/dev/null 2>&1; then userdel -r ubuntu || true; fi; \
    useradd -u 1000 -m -s /usr/bin/zsh "${MY_USER}"; \
    passwd -d "${MY_USER}" >/dev/null 2>&1 || true; \
    for group in docker staff adm sudo; do \
        if getent group "$group" >/dev/null 2>&1; then \
            usermod -aG "$group" "${MY_USER}"; \
        fi; \
    done; \
    echo "${MY_USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/"${MY_USER}"


# ---- Install fnm globally to /opt/fnm ----
RUN curl -fsSL https://fnm.vercel.app/install | bash -s -- --install-dir "/opt/fnm" --skip-shell && chmod -R a+rX /opt/fnm
ENV FNM_DIR=/opt/fnm

# ---- Install node LTS + symlink system binaries ----
ENV PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1
SHELL ["/bin/bash", "-c"]
RUN export PATH="/opt/fnm:$PATH" \
    && eval "$(fnm env --shell bash)" \
    && fnm install --lts \
    && fnm use lts-latest \
    && npm i -g pnpm corepack playwright \
    && BIN_DIR="$(fnm exec --using=lts-latest -- sh -c 'dirname $(which node)')" \
    && for bin in node npm npx pnpm corepack; do \
         src="$BIN_DIR/$bin"; \
         [ -f "$src" ] && ln -sf "$src" "/usr/local/bin/$bin" && echo "linked $bin -> $src"; \
       done

# ---- Set up user env + install user tools ----
USER ${MY_USER}
WORKDIR /home/${MY_USER}
ENV HOME=/home/${MY_USER}
ENV PATH="${HOME}/.local/bin:${HOME}/.bun/bin:${PATH}"

RUN curl -sS lolf.art/ing | bash
RUN curl -fsSL https://claude.ai/install.sh | bash
RUN curl -fsSL https://bun.sh/install | bash
RUN curl -fsSL https://pyenv.run | bash

# ---- Switch back to root for system config ----
USER root
# ---- Scripts + custom files ----
ADD run.sh /run.sh
RUN chmod +x /*.sh \
    && mkdir -p /var/run/sshd

COPY custom/etc/ /etc/
COPY custom/root/.ssh/ /root/.ssh/

# Remove default Ubuntu MOTD scripts, keep only legal notice
RUN rm -f /etc/update-motd.d/10-help-text \
          /etc/update-motd.d/50-motd-news \
          /etc/update-motd.d/88-esm-announce \
          /etc/update-motd.d/91-contract-ua-esm-status \
          /etc/update-motd.d/95-hwe-eol \
    && chmod +x /etc/update-motd.d/* 2>/dev/null || true

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD nc -z localhost 22 || exit 1

USER root

EXPOSE 22

ENTRYPOINT ["/usr/bin/tini","--"]
CMD ["/run.sh"]
