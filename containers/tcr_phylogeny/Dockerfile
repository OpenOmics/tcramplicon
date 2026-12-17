# TCR-amplicon phylogeny container image

# Build:
#   docker build --platform linux/amd64 --no-cache -t tcr_phylogeny containers/tcr_phylogeny

FROM mambaorg/micromamba:2.10.0

LABEL org.opencontainers.image.title="TCR Phylogeny"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN apt-get update \
    && apt-get install -y --no-install-recommends procps \
    && rm -rf /var/lib/apt/lists/*

# Install dependencies from environment YML
ENV PATH="/opt/conda/bin:${PATH}"
ENV PYTHONNOUSERSITE=1
COPY environment.yml /tmp/environment.yml
RUN micromamba install --yes --name base --strict-channel-priority --file /tmp/environment.yml \
    && micromamba clean --all --yes \
    && rm /tmp/environment.yml

ENTRYPOINT []
CMD ["/bin/bash"]
