ARG PYTHON_IMAGE=europe-north1-docker.pkg.dev/cgr-nav/pull-through/nav.no/python

FROM ${PYTHON_IMAGE}:3.14-dev AS build
ARG TARGETARCH

USER 0:0
WORKDIR /home/python
ENV UV_PYTHON=/usr/bin/python \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/home/python/.venv \
    UV_COMPILE_BYTECODE=1

COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

COPY src/ src/
RUN touch README.md && uv sync --frozen --no-dev --no-editable

RUN ["/usr/bin/python", "-c", "import pathlib,sys; pathlib.Path('/tmp/builder-python-version').write_text('.'.join(map(str, sys.version_info[:3])))"]

RUN case "$TARGETARCH" in \
        amd64) QUARTO_ARCH=amd64 ;; \
        arm64) QUARTO_ARCH=arm64 ;; \
        *) echo "Unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && wget -q "https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-${QUARTO_ARCH}.tar.gz" -O /tmp/quarto.tar.gz \
    && mkdir -p /opt/quarto \
    && tar -xzf /tmp/quarto.tar.gz -C /opt/quarto --strip-components=1 \
    && rm /tmp/quarto.tar.gz

RUN ["/usr/bin/python", "-c", "import pathlib,shutil; source=pathlib.Path('/usr/lib/libcrypt.so.1'); assert source.is_file(), f'Missing libcrypt: {source}'; target=pathlib.Path('/tmp/libcrypt.so.1'); shutil.copyfile(source,target); assert target.is_file() and not target.is_symlink(), f'Expected a real libcrypt file: {target}'"]

FROM ${PYTHON_IMAGE}:3.14 AS runtime

USER 0:0
WORKDIR /home/python
ENV PATH="/home/python/.venv/bin:/opt/quarto/bin:/bin:$PATH" \
    HOME=/home/python \
    QUARTO_PYTHON="/home/python/.venv/bin/python" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    DENO_DIR=/home/python/deno \
    XDG_CACHE_HOME=/home/python/cache \
    XDG_DATA_HOME=/home/python/share

# Quarto needs Bash/env and basic tools; BusyBox provides env, sh, and the required utilities.
COPY --from=build /bin/bash /bin/bash
COPY --from=build /bin/busybox /bin/busybox
COPY --from=build /tmp/libcrypt.so.1 /usr/lib/libcrypt.so.1
RUN ["/usr/bin/python", "-c", "from pathlib import Path; tools=('/usr/bin/env','/bin/sh','/bin/dirname','/bin/basename','/bin/readlink','/bin/uname','/bin/cat','/bin/which'); [(Path(tool).unlink(missing_ok=True),Path(tool).symlink_to('/bin/busybox')) for tool in tools]"]

COPY --from=build /home/python/.venv /home/python/.venv
COPY --from=build /opt/quarto /opt/quarto
COPY --from=build /tmp/builder-python-version /tmp/builder-python-version
RUN ["/usr/bin/python", "-c", "import pathlib,sys; expected=pathlib.Path('/tmp/builder-python-version').read_text(); actual='.'.join(map(str,sys.version_info[:3])); assert actual == expected, f'Python patch mismatch: builder={expected}, runtime={actual}'; pathlib.Path('/tmp/builder-python-version').unlink()"]

COPY --chown=1069:1069 _quarto.yml index.qmd main.py ./
COPY --chown=1069:1069 datafortelling/ datafortelling/
COPY --chown=1069:1069 assets/ assets/

# Nais runs the job with UID and GID 1069.
RUN /bin/busybox addgroup -g 1069 python \
    && /bin/busybox adduser -D -H -u 1069 -G python -h /home/python python \
    && /bin/busybox mkdir -p "$DENO_DIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" \
    && /bin/busybox chown 1069:1069 "$HOME" "$DENO_DIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"

USER 1069:1069
RUN ["/home/python/.venv/bin/python", "-c", "from datafortelling_utils.config import bigquery_kilde"]
ENTRYPOINT ["python", "main.py"]
