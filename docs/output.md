# OpenOmics/tcramplicon: Output

## Introduction

This document describes the output produced by the pipeline.

Start with `tcr_pod5/summary/well_summary.tsv` and `tcr_pod5/multiqc/tcr_multiqc.html`. Use `accepted_consensus.fasta` for sequences that pass the configured gates; diagnostic FASTAs contain sequences requiring review.

## Pipeline overview

The pipeline performs the following stages:

1. [POD5 audit and scheme preparation](#pod5-audit-and-scheme-preparation).
2. [Basecalling, demultiplexing and primer trimming](#basecalling-demultiplexing-and-primer-trimming).
3. [Competitive alignment and target inference](#competitive-alignment-and-target-inference).
4. [Well QC and consensus polishing](#well-qc-and-consensus-polishing).
5. [Final summaries and consensus sequences](#final-summaries-and-consensus-sequences).
6. [Optional phylogeny](#optional-phylogeny).
7. [MultiQC](#multiqc) and [pipeline information](#pipeline-information).

Not every well reaches every stage. Empty wells still appear in the final summary; rejected or insufficiently supported wells may have no polished sequence. Optional outputs appear only when enabled and supported by the available evidence.

### POD5 audit and scheme preparation

| Location | Contents |
| --- | --- |
| `tcr_pod5/audit/pod5_audit.json` | Input inventory, metadata checks, empty-file findings and duplicate-read checks. |
| `tcr_pod5/audit/pod5_read_ids.tsv` | Raw read UUID provenance. |
| `tcr_pod5/<batch>/scheme/scheme/` | Generated barcode arrangement, barcode/primer sequences, well mapping, full reference panel and input provenance. |

The audit checks the supplied sequencing kit against nonblank POD5 metadata and rejects repeated raw read UUIDs within or across batches. The scheme is generated from the paired-primer table. Audit failures may leave evidence only in the task work directory.

### Basecalling, demultiplexing and primer trimming

| Location | Main files |
| --- | --- |
| `tcr_pod5/<batch>/basecalling/` | `calls.bam`, `basecall_summary.tsv`, `basecall_provenance.json`, Dorado logs. |
| `tcr_pod5/<batch>/demultiplexing/demux/` | `manifest.json`, `settings.json`, per-well BAMs, unclassified reads and Dorado summaries. |
| `tcr_pod5/<batch>/wells/<well>/trimming/` | `clean.bam`, `<well>.fastq.gz`, `trim_failed.bam`, `trim_stats.json`, `trim_audit.tsv` and trimming log. |

Basecalling retains untrimmed reads and move/model metadata. Demultiplexing requires both barcode ends and retains unclassified reads. Primer trimming is followed by an independent boundary check; failed reads remain available for inspection.

BAM is the authoritative intermediate for model metadata and polishing; FASTQ is an additional output. `--save_basecalls false` prevents publication of `calls.bam` but does not remove the basecalling step.

### Competitive alignment and target inference

| Location | Main files |
| --- | --- |
| `tcr_pod5/<batch>/wells/<well>/alignment/` | `aligned.bam` and `aligned.bam.bai`, mapped against the complete reference panel. |
| `tcr_pod5/<batch>/target_inference/targets/` | `inferred_targets.bed`, `inferred_targets.json`, `target_summary.tsv`, `boundary_evidence.tsv`. |

Target intervals are inferred from qualifying reads pooled across wells in each batch. The BED contains only successfully `INFERRED` intervals in original-reference coordinates. JSON/TSV reports include all reference members, support, settings and provenance, including references with `INSUFFICIENT_SUPPORT` or `UNSTABLE_BOUNDARIES`.

A missing target does not create a full-reference fallback: affected wells remain `REVIEW_TARGET_NOT_INFERRED`. Reads assigned to unsupported references still contribute to mixture checks. With an expected-construct list, a sentinel-dominated well is `REVIEW_UNEXPECTED_CONSTRUCT` and cannot produce an accepted consensus.

Inspect boundary support before interpreting the consensus. Inference is empirical and can be affected by systematic truncation or shared deletions; it is not independent confirmation of the complete PCR product.

### Well QC and consensus polishing

| Location | Contents |
| --- | --- |
| `tcr_pod5/<batch>/wells/<well>/heterogeneity/qc/` | `decision.json`, `read_assignments.tsv`, allele/linked-variation evidence, and eligible diagnostic drafts with masking information. |
| `tcr_pod5/<batch>/wells/<well>/consensus/consensus_result/` | Post-polish `decision.json`, masking information, and accepted or review FASTA where eligible. |
| `tcr_pod5/<batch>/wells/<well>/consensus/` | Raw `polished.fasta`, `polished_aligned.bam` and index for post-polish inspection. |

QC evaluates both mixtures between constructs and variation within a construct. It also checks read quality, mapping ambiguity, target coverage, strand support and split alignments. Polishing eligibility is separate from final acceptance: some review wells can be polished but still fail acceptance gates. Raw `polished.fasta` is intermediate evidence, not automatically an accepted result.

A deletion is not automatically rejected. A consistent, supported deletion may be represented in the draft; mixed or uncertain deletion evidence can lead to review or rejection. Post-polish checks may resolve an earlier variation flag only when the required read-level evidence is retained. Reasons and reassessment results are recorded in decision JSON and the final summary.

Default final acceptance requires at least 50 supporting reads, sufficient support on both strands, depth of at least 20 at callable positions, 80% base support and 98% callable sequence, alongside the other mixture/structural checks. Unsupported or conflicting positions are masked rather than filled from the reference. Exact settings are recorded in the QC evidence and configured through [qc_defaults.json](../assets/tcr_pod5/qc_defaults.json) or `--qc_config`.

### Final summaries and consensus sequences

All files below are under `tcr_pod5/summary/`.

| File | Meaning |
| --- | --- |
| `well_summary.tsv` | One row per expected batch/well, including final status, reasons/warnings, construct assignment, read support, target information, diagnostic availability and reassessment fields. |
| `run_summary.json` | Counts of statuses, accepted/diagnostic sequences, resolved review reasons and batch target reports. |
| `accepted_consensus.fasta` | Final `CONSENSUS_PASS` sequences only. |
| `diagnostic_consensus.fasta` | At most one sequence per eligible final `REVIEW` well: polished when available, otherwise an unpolished masked draft. |
| `review_consensus.fasta` | The polished subset of `diagnostic_consensus.fasta`, retained for compatibility. |

**Do not concatenate the two review/diagnostic FASTAs:** their polished records overlap. Diagnostic records are labelled `DIAGNOSTIC_POLISHED` or `DIAGNOSTIC_UNPOLISHED` with `accepted=false`. A review well may have no diagnostic sequence if evidence is insufficient or blocked. Rejected wells are excluded from both final accepted and diagnostic collections even if an earlier draft exists.

| Final status | Interpretation |
| --- | --- |
| `CONSENSUS_PASS` | Passed the configured final gates; included in the accepted FASTA. |
| `REVIEW` | Requires investigation; may have a diagnostic sequence, but is not accepted. |
| `REJECT` | Failed a hard rejection criterion, such as strong mixture evidence; evidence is retained. |
| `NO_READS` | No reads classified to that expected well. |

`PASS_SCREEN` is an intermediate screening state, not a final accepted consensus. An all-rejected run can legitimately produce empty accepted and diagnostic FASTAs. Sequence IDs include batch and well to avoid collisions.

`usable_reads` counts assigned reads across constructs, while `selected_reads` counts the complete dominant subset selected for reconstruction. Diagnostic callability can differ from the pre-polish `callable_fraction`; consult `diagnostic_callable_fraction` and the decision JSON rather than treating these as interchangeable.

Variant positions in heterogeneity reports refer to the original full reference. Target intervals use that same reference coordinate system. Mask BEDs refer to their associated output sequence after indels, whose coordinates may differ from the reference.

These outcomes describe the evidence at the configured thresholds. They do not prove a well began with one physical molecule, and read counts should not be used to estimate original molecule counts.

### Optional phylogeny

With `--phylogeny`, each batch publishes `tcr_pod5/<batch>/phylogeny/`.

| File(s) | Contents |
| --- | --- |
| `phylogeny.json` | `COMPLETE`/`SKIPPED` status, reason, settings, versions, input hashes and commands. |
| `sequence_metadata.tsv`, `excluded_wells.tsv` | Included tip identities, QC status and reasons for exclusions. |
| `reference_crops.tsv`, `references_aligned.fasta`, `cropped_references.fasta` | Reference-only alignment and projection of inferred target intervals onto the full panel. |
| `sequences.fasta`, `sequences_aligned.fasta` | Selected reference and consensus sequences before/after MAFFT alignment. |
| `tree_input.fasta`, `alignment_metrics.tsv` | Tree input and per-tip gap/ambiguity metrics. |
| `best_tree.nwk`, `supported_tree.nwk`, `bootstrap_trees.nwk`, `fitted_model.txt` | RAxML-NG trees, bootstrap replicates and fitted model. |
| `tree.svg`, `raxml/`, logs | Visualisation and supporting execution files. |

The analysis includes accepted consensuses, available final review diagnostics, and the full reference panel cropped using supported inferred intervals. Review sequences remain explicitly labelled; rejected/no-read wells do not supply consensus tips. All-N/gap alignment columns are removed from tree input, while invariant columns and identical tips are retained.

Unsupported crops, insufficient distinguishable sequences, or inadequate informative sites can yield `SKIPPED` with a reason rather than a fabricated tree. Available tables/alignments are retained; early skips may lack an alignment. Tool failures or missing required evidence fail visibly.

The tree is exploratory and unrooted. Its display orientation is arbitrary, and bootstrap support does not convert a review sequence into an accepted consensus or establish natural ancestry. This analysis never changes upstream decisions or consensus sequences.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

Files under `tcr_pod5/multiqc/` include:

- `tcr_multiqc.html`: combined report across all batches.
- `multiqc_config.yaml`, exported tables/plots and `report_data.json`: report configuration and collected data.
- `collector_manifest.json`, `input_manifest.json`: collector provenance and staged source mapping.
- `report_software_versions.json`, `multiqc.log`: reporting software versions and render log.

</details>

The custom report summarises audit, basecalling, demultiplexing, trimming, assignments, targets, well QC, polishing and final sequences. It keeps accepted sequences separate from diagnostics and includes consistency findings and recorded settings. When enabled, phylogeny adds alignment/tree sections and embedded downloads. Exploratory audit sections are not generated by the production workflow.

The report consumes files from workflow channels rather than scanning the published results directory. It supports empty polishing channels and zero accepted sequences. A failed MultiQC render fails visibly; `--skip_multiqc` disables reporting without disabling the analysis. The report is intended for completed outputs, not partial-run monitoring, and does not change well classifications.

MultiQC displays `REJECT_LINKED_VARIANTS` and `REJECT_POSTPOLISH_LINKED_VARIANTS` as readable aliases for historical `*_LINKED_HAPLOTYPES` reason codes. Source JSON/TSV codes are unchanged. Diagnostic polished sequences are a subset of all diagnostics, not an additional set to count.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

Files under `pipeline_info/` include:

- `execution_report_<suffix>.html`: execution summary and available task resource measurements.
- `execution_timeline_<suffix>.html`: task scheduling and durations.
- `execution_trace_<suffix>.txt`: task status, native scheduler IDs, exit codes and available resource metrics.
- `pipeline_dag_<suffix>.html`: workflow dependency diagram.
- `params_<timestamp>.json`: recorded pipeline parameters.
- `pipeline_report.html` and `pipeline_report.txt`: completion summaries when the email-reporting path is enabled with `--email` or `--email_on_fail`.

</details>

The execution-report suffix defaults to a timestamp and can be set using `--trace_report_suffix`. Parameters use a separate timestamp. Resource measurements may be missing after abrupt task failures; inspect task logs and scheduler accounting if necessary.

The current workflow does not produce the inactive template's `samplesheet.valid.csv` or combined `software_versions.yml`. Use basecalling provenance, reporting versions and optional phylogeny provenance for the corresponding software details.

## Detailed technical notes

Additional algorithm, QC and standalone-reporting details remain in [TCR workflow](tcr_pod5.md), [target inference](tcr_pod5_target_inference.md), [MultiQC](tcr_multiqc.md), and [phylogeny](tcr_phylogeny.md). Those documents retain historical migration instructions; use [Usage](usage.md) for current commands, parameter names and container setup.
