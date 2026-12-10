# TCR-amplicon core container image

# Build:
#   docker build --platform linux/amd64 --no-cache -t tcr_core containers/tcr_core

FROM mambaorg/micromamba:2.10.0

LABEL org.opencontainers.image.title="TCR Core" \
      org.opencontainers.image.description="Base environment for TCR-amplicon with Dorado 2.1.2"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN test "$(dpkg --print-architecture)" = amd64 \
    && apt-get update \
    && apt-get install -y --no-install-recommends procps curl ca-certificates libgomp1 libatomic1 \
    && rm -rf /var/lib/apt/lists/*

# Install dependencies from environment YML
ENV PATH="/opt/dorado/bin:/opt/conda/bin:${PATH}"
ENV PYTHONNOUSERSITE=1
COPY environment.yml /tmp/environment.yml
RUN micromamba install --yes --name base --strict-channel-priority --file /tmp/environment.yml \
    && micromamba clean --all --yes \
    && rm /tmp/environment.yml

# Install Dorado 2.1.2
RUN curl -fL --retry 3 \
        https://cdn.oxfordnanoportal.com/software/analysis/dorado-2.1.2-linux-x64.tar.gz \
        -o /tmp/dorado.tar.gz \
    && mkdir -p /opt/dorado \
    && tar -xzf /tmp/dorado.tar.gz -C /opt/dorado --strip-components=1 \
    && rm /tmp/dorado.tar.gz

ENTRYPOINT []
CMD ["/bin/bash"]
