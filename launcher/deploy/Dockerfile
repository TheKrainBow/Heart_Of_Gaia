# The sandbox deploy-tags.sh builds pushed tags in: no network, only the tag's files.
# Godot and its Windows export templates come from the host (deploy-tags.sh install).
FROM debian:bookworm-slim
RUN apt-get update \
	&& apt-get install -y --no-install-recommends g++-mingw-w64-x86-64-posix binutils-mingw-w64-x86-64 libfontconfig1 \
	&& rm -rf /var/lib/apt/lists/*
COPY godot /usr/local/bin/godot
COPY templates /opt/godot-data/godot/export_templates/4.8.stable
# The project's user:// (.heart_of_gaia) is created there too, as the build user.
RUN chmod 1777 /opt/godot-data
# Godot finds its templates under XDG_DATA_HOME; its settings and caches go to /tmp.
ENV GODOT=/usr/local/bin/godot XDG_DATA_HOME=/opt/godot-data XDG_CONFIG_HOME=/tmp/godot-config XDG_CACHE_HOME=/tmp/godot-cache HOME=/tmp
