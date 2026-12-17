# OpenOmics/tcramplicon


<!--
[![GitHub Actions CI Status](https://github.com/OpenOmics/tcramplicon/actions/workflows/nf-test.yml/badge.svg)](https://github.com/OpenOmics/tcramplicon/actions/workflows/nf-test.yml)
-->
<!--
[![GitHub Actions Linting Status](https://github.com/OpenOmics/tcramplicon/actions/workflows/linting.yml/badge.svg)](https://github.com/OpenOmics/tcramplicon/actions/workflows/linting.yml)
-->
<!--
[![Cite with Zenodo](http://img.shields.io/badge/DOI-10.5281/zenodo.XXXXXXX-1073c8?labelColor=000000)](https://doi.org/10.5281/zenodo.XXXXXXX)
-->
[![nf-test](https://img.shields.io/badge/unit_tests-nf--test-337ab7.svg)](https://www.nf-test.com)

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A525.10.4-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![nf-core template version](https://img.shields.io/badge/nf--core_template-4.2.2-green?style=flat&logo=nfcore&logoColor=white&color=%2324B064&link=https%3A%2F%2Fnf-co.re)](https://github.com/nf-core/tools/releases/tag/4.2.2)
<!-- Conda support is currently inactive; retain this badge for future support
[![run with conda](http://img.shields.io/badge/run%20with-conda-3EB049?labelColor=000000&logo=anaconda)](https://docs.conda.io/en/latest/)
-->
[![run with docker](https://img.shields.io/badge/run%20with-docker-0db7ed?labelColor=000000&logo=docker)](https://www.docker.com/)
[![run with singularity](https://img.shields.io/badge/run%20with-singularity-1d355c.svg?labelColor=000000)](https://sylabs.io/docs/)
[![Launch on Seqera Platform](https://img.shields.io/badge/Launch%20%F0%9F%9A%80-Seqera%20Platform-%234256e7)](https://cloud.seqera.io/launch?pipeline=https://github.com/OpenOmics/tcramplicon)

## Introduction

**OpenOmics/tcramplicon** is a bioinformatics analysis pipeline that generates quality-controlled, per-well consensus sequences from Oxford Nanopore TCR amplicon POD5 data. The pipeline uses Dorado to convert raw sequencing signals into DNA sequences, separate reads by their custom barcodes, remove primer sequences, and align reads to a reference to build and refine a consensus sequence for each well. Additionally, it identifies the likely target sequences within each batch and identifies wells with mixed populations of sequences. Outputs include accepted consensus and diagnostic FASTAs, per-well decisions, a combined MultiQC report, and optional per-batch phylogeny.

## Usage

> [!NOTE]
> If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.


First, prepare a samplesheet with your input data that looks as follows. An example can be found here: [batches.example.csv](assets/tcr_pod5/batches.example.csv):


`samplesheet.csv`:

```csv
batch,pod5_dir,primer_table,sequencing_kit,basecall_model,reference_fasta,expected_constructs
batch_run1,/data/project/input/run1/pod5,/data/project/input/run1/primers.tsv,SQK-LSK114,/data/models/REPLACE_WITH_COMPATIBLE_VERSIONED_MODEL,/data/project/references/all_TCR_reference.fasta,PID1234_ABC;PID1234_DEF
```

Now, you can run the pipeline using:

```bash
nextflow run OpenOmics/tcramplicon \
   -profile <docker/singularity/.../institute> \
   --input samplesheet.csv \
   --polish_models <PATH/TO/DORADO/MODELS>
   --outdir <OUTDIR>
```

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

For more details and further functionality, please refer to the [Usage documentation](docs/usage.md) and the [Output Documentation](docs/output.md).

### Running on Biowulf HPC

Please refer to [Running on Biowulf](docs/usage.md#running-on-biowulf) for Biowulf HPC specific functionality.


## Credits

OpenOmics/tcramplicon was originally written by Skyler Kuhn.

We thank the following people for their extensive assistance in the development of this pipeline:


## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md).

## Citations

<!-- TODO nf-core: Add citation for pipeline after first release. Uncomment lines below and update Zenodo doi and badge at the top of this file. -->
<!-- If you use OpenOmics/tcramplicon for your analysis, please cite it using the following doi: [10.5281/zenodo.XXXXXX](https://doi.org/10.5281/zenodo.XXXXXX) -->

<!-- TODO nf-core: Add bibliography of tools and data used in your pipeline -->

An extensive list of references for the tools used by the pipeline can be found in the [`CITATIONS.md`](CITATIONS.md) file.

This pipeline uses code and infrastructure developed and maintained by the [nf-core](https://nf-co.re) community, reused here under the [MIT license](https://github.com/nf-core/tools/blob/main/LICENSE).

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
