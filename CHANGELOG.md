# OpenOmics/tcramplicon: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - 2026-12-22

Initial release of OpenOmics/tcramplicon, created with the [nf-core](https://nf-co.re/) template. The custom TCR-amplicon workflow was migrated from the OpenOmics viralrecon fork while retaining the nf-core pipeline structure.

### Added

- TCR amplicon analysis starting from Oxford Nanopore POD5 data. This includes Dorado basecalling, custom barcode demultiplexing, primer trimming, and alignment of reads to a reference construct to build and refine a consensus sequence for each well.
- Batch-level target inference and per-well mixture and consensus QC, with accepted and diagnostic FASTA outputs.
- Combined MultiQC reporting and optional per-batch phylogeny.
- Versioned GHCR container images for the core workflow, phylogeny, and MultiQC.
- Biowulf configuration extending the nf-core institutional profile,
  with GPU allocation, shared container storage, and polishing models.
- A `tcramplicon` alias for a simplified Biowulf execution command.
- Pipeline usage and output documentation.

### Changed

- Consolidated TCR amplicon analysis into the sole pipeline workflow and removed
  unused viralrecon-specific functionality.
- Updated workflow syntax for compatibility with the Nextflow strict
  syntax parser.

### Fixed

- Changes a POD5 and basecalled read-count mismatch error into a warning and continues with basecalled reads.

