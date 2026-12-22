# OpenOmics/tcramplicon: Usage

## Input

### Samplesheet
You will need to create a samplesheet with information about the samples you would like to analyse before running the pipeline. Use this parameter to specify its location. It has to be a comma-separated file with these columns, and a header row as shown in the examples below.

```bash
--input '[path to samplesheet file]'
```

Each row is a sequencing batch. There is an example here: [batches.example.csv](../assets/tcr_pod5/batches.example.csv)

```csv
batch,pod5_dir,primer_table,sequencing_kit,basecall_model,reference_fasta,expected_constructs
batch_run1,/data/project/input/run1/pod5,/data/project/input/run1/primers.tsv,SQK-LSK114,/data/models/REPLACE_WITH_COMPATIBLE_VERSIONED_MODEL,/data/project/references/all_TCR_reference.fasta,PID201588_APC;PID201588_PIK3CA
batch_run2,/data/project/input/run2/pod5,/data/project/input/run2/primers.tsv,SQK-LSK114,/data/models/REPLACE_WITH_COMPATIBLE_VERSIONED_MODEL,/data/project/references/all_TCR_reference.fasta,PID201588_APC;PID201588_PIK3CA
```

| Column | Required | Description |
| --- | --- | --- |
| `batch` | Yes | Unique batch ID |
| `pod5_dir` | Yes | Directory containing `.pod5` files. |
| `primer_table` | Yes | Complete paired-primer TSV for the batch |
| `sequencing_kit` | Yes | ONT library kit |
| `basecall_model` | Yes | Pre-downloaded, compatible simplex model directory containing `config.toml` |
| `reference_fasta` | Yes | Full competitive reference FASTA |
| `expected_constructs` | No | Semicolon-separated reference IDs eligible for consensus. Other panel members remain contamination sentinels. If omitted or empty, all references are eligible. |


### Dorado models

The two model settings serve different stages:

- CSV `basecall_model` selects the versioned simplex model used for that batch's basecalling. It must be compatible with Dorado 2.1.2.
- `--polish_models` supplies a pre-populated polishing-model cache. Dorado selects the polishing model using the basecalling metadata retained in BAM.


## Requirements

- Dorado basecalling leverages GPU usage. 

- The workflow uses three images hosted under `ghcr.io/openomics/tcramplicon`:

| Image tag | Main dependencies |
| --- | --- |
| `tcr_core-1.0.0` | Dorado 2.1.2, Python 3.11, samtools 1.21, POD5 0.3.28 |
| `tcr_phylogeny-1.0.0` | Python 3.11, MAFFT 7.526, RAxML-NG 1.2.2, Biopython 1.85, Matplotlib 3.10.3 |
| `tcr_multiqc-1.0.0` | Python 3.11, MultiQC 1.30, Matplotlib 3.10.3 |

Dockerfiles and environment YMLs are in [containers](../containers).



## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run OpenOmics/tcramplicon \
    -profile singularity,gpu \
    --input samplesheet.csv \
    --polish_models /path/to/dorado/model_cache \
    --outdir results
```

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run OpenOmics/tcramplicon -profile singularity,gpu -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
polish_models: '/path/to/dorado/model_cache'
outdir: './results/'
<...>
```

### Running on Biowulf

First, load the module and use the Biowulf convenience alias for a simpler run command. The convenience alias `tcramplicon` forwards arguments to `nextflow run "$TCRAMPLICON_HOME" -profile biowulf`. 

```bash
module load openomics/tcramplicon
tcramplicon --input samplesheet.csv --outdir results
```

Help and version are available with:
```bash
tcramplicon --help
tcramplicon --version
```

Direct execution is always available:

```bash
module load openomics/tcramplicon
nextflow run "$TCRAMPLICON_HOME" \
    -profile biowulf \
    --input samplesheet.csv --outdir results
```

The profile loads the institutional nf-core Biowulf configuration and the pipeline-specific [conf/biowulf.config](../conf/biowulf.config). This enables Singularity, uses `norm` for CPU tasks, and requests an A100 GPU for basecalling.

The pipeline-specific defaults are:

- Shared SIF library: `/data/OpenOmics/SIFs`
- Polishing-model cache: `/data/OpenOmics/references/tcramplicon/dorado_models/2.1.2/`


### Optional analysis settings

| Parameter | Default / purpose |
| --- | --- |
| `--expected_pairs` | `48`; change only for an intentionally different complete primer scheme |
| `--barcode_errors` | `1`; barcode edit penalty |
| `--qc_config` | JSON overrides for [qc_defaults.json](../assets/tcr_pod5/qc_defaults.json); omitted keys retain defaults |
| `--allow_empty_pod5` | `false`; allow audited empty files |
| `--save_basecalls` | `true`; set `false` to omit publication of the large basecalled BAM |
| `--basecall_device` / `--polish_device` | `cuda:0` / `cpu` |
| `--skip_multiqc` | `false`; disable the MultiQC report |
| `--phylogeny` | `false`; enable separate per-batch MAFFT/RAxML-NG analysis |
| `--phylogeny_model` | `GTR+G`; no automatic model selection |
| `--phylogeny_bootstraps` | `200`; bootstrap replicates |
| `--phylogeny_seed` | `17`; random seed |
| `--phylogeny_min_target_overlap` | `0.85`; minimum retained fraction of donor target intervals |

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull OpenOmics/tcramplicon
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [OpenOmics/tcramplicon releases page](https://github.com/OpenOmics/tcramplicon/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please send us a message on [Slack](https://nf-co.re/join/slack) on the [`#configs` channel](https://nfcore.slack.com/channels/configs).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
