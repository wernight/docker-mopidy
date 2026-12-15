FROM debian:trixie-slim

RUN set -ex \
    # Official Mopidy install for Debian/Ubuntu along with some extensions
    # (see https://docs.mopidy.com/stable/installation/debian/ )
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y \
        ca-certificates \
        curl \
        dumb-init \
        gstreamer1.0-alsa \
        gstreamer1.0-plugins-bad \
        python3-cairo \
        python3-venv \
 && mkdir -p /etc/apt/keyrings \
 && curl -fL https://apt.mopidy.com/mopidy-archive-keyring.gpg -o /etc/apt/keyrings/mopidy-archive-keyring.gpg \
 && curl -fL https://apt.mopidy.com/trixie.sources -o /etc/apt/sources.list.d/mopidy.sources \
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y \
        mopidy \
        mopidy-soundcloud \
        mopidy-spotify \
    # Clean-up
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* ~/.cache

COPY Pipfile Pipfile.lock /

# Extensions that are not packaged for Debian are installed from the lock file
# into a virtualenv layered on top of the system packages: whatever the distro
# already provides at the locked version (Mopidy, PyGObject, pycairo) is kept,
# anything else (or newer) lands in the virtualenv and takes precedence.
ENV PYTHONPATH=/opt/mopidy/lib/python3.13/site-packages
RUN set -ex \
 && python3 -m venv --system-site-packages /opt/mopidy \
 && python3 -m venv /tmp/pipenv \
 && /tmp/pipenv/bin/pip install --no-cache-dir pipenv \
 && cd / \
 && VIRTUAL_ENV=/opt/mopidy PATH=/opt/mopidy/bin:$PATH PIP_NO_CACHE_DIR=1 \
        /tmp/pipenv/bin/pipenv install --deploy \
 && rm -rf /tmp/* /var/tmp/* ~/.cache

RUN set -ex \
 && mkdir -p /var/lib/mopidy/.config \
 && ln -s /config /var/lib/mopidy/.config/mopidy

# Start helper script.
COPY entrypoint.sh /entrypoint.sh

# Default configuration.
COPY mopidy.conf /config/mopidy.conf

# Copy the pulse-client configuratrion.
COPY pulse-client.conf /etc/pulse/client.conf

# Allows any user to run mopidy, but runs by default as a randomly generated UID/GID.
ENV HOME=/var/lib/mopidy
RUN set -ex \
 && usermod -G audio,sudo mopidy \
 && chown mopidy:audio -R $HOME /entrypoint.sh \
 && chmod go+rwx -R $HOME /entrypoint.sh

# Runs as mopidy user by default.
USER mopidy

# Basic check,
RUN /usr/bin/dumb-init /entrypoint.sh /usr/bin/mopidy --version

VOLUME ["/var/lib/mopidy/local", "/var/lib/mopidy/media"]

EXPOSE 6600 6680 5555/udp

ENTRYPOINT ["/usr/bin/dumb-init", "/entrypoint.sh"]
CMD ["/usr/bin/mopidy"]

HEALTHCHECK --interval=5s --timeout=2s --retries=20 \
    CMD curl --connect-timeout 5 --silent --show-error --fail http://localhost:6680/ || exit 1
