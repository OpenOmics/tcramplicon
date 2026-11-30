import groovy.json.JsonSlurper
import java.nio.file.Files
import java.util.stream.Collectors

include {
    TCR_POD5_AUDIT; TCR_PREPARE; TCR_DORADO_BASECALL; TCR_DORADO_DEMUX;
    TCR_DORADO_TRIM; TCR_ALIGN; TCR_INFER_TARGETS; TCR_WELL_QC; TCR_DORADO_POLISH; TCR_REPORT
} from '../modules/local/tcr_pod5/main'
include { TCR_MULTIQC } from '../modules/local/tcr_multiqc/main'
include { TCR_PHYLOGENY } from '../modules/local/tcr_phylogeny/main'

// Template reporting imports retained for future integration (inactive).
// Their original usage is preserved in the reference block at the end of this file.
// include { MULTIQC                } from '../modules/nf-core/multiqc/main'
// include { paramsSummaryMap       } from 'plugin/nf-schema'
// include { paramsSummaryMultiqc   } from '../subworkflows/nf-core/utils_nfcore_pipeline'
// include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
// include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_tcramplicon_pipeline'

// Pass only the report inputs, never BAM/POD5 files or a published results tree.
def tcrReportFiles(prefix, directory, names) {
    names.collect { name -> tuple("${prefix}/${name}".toString(), directory.resolve(name)) }
}

def localPath(base, value) {
    if (!value || value.toString().contains('\n') || value.toString().contains('\r'))
        error 'Missing path or newline in TCR samplesheet path'
    if (value.toString().contains('://'))
        error 'This TCR extension currently requires local/shared-filesystem paths, not remote URLs'
    def p = java.nio.file.Paths.get(value.toString())
    file(p.isAbsolute() ? p : base.resolve(p).normalize(), checkIfExists: true)
}

workflow TCRAMPLICON {
    take:
    samplesheet // path: POD5 samplesheet; one row per batch

    main:
    if (!samplesheet) error 'POD5 mode requires --tcr_input batches.csv'
    if (!params.outdir) error 'POD5 mode requires --outdir'
    if (!params.tcr_polish_models) error 'Provide --tcr_polish_models with a pre-populated Dorado polishing model cache'
    if (!(params.tcr_expected_pairs instanceof Number) || params.tcr_expected_pairs < 1)
        error '--tcr_expected_pairs must be a positive integer'

    def input = file(samplesheet, checkIfExists: true)
    def root = input.toAbsolutePath().parent
    def tooling = Channel.value([
        file("${projectDir}/bin/tcr_pod5.py", checkIfExists: true),
        file("${projectDir}/bin/tcr_pod5_core.py", checkIfExists: true),
        file("${projectDir}/bin/tcr_pod5_targets.py", checkIfExists: true)
    ])
    def settings = Channel.value(file(params.tcr_qc_config ?: "${projectDir}/assets/tcr_pod5/qc_defaults.json", checkIfExists: true))
    def models = Channel.value(file(params.tcr_polish_models, checkIfExists: true))

    ch_batches = Channel.fromPath(input)
        .splitCsv(header: true, strip: true)
        .map { row ->
            for (key in ['batch','pod5_dir','primer_table','sequencing_kit','basecall_model','reference_fasta'])
                if (!row[key]) error "Missing ${key} in TCR samplesheet"
            if (!(row.batch ==~ /[A-Za-z0-9][A-Za-z0-9_.-]*/)) error "Unsafe batch ID: ${row.batch}"
            def pod5dir = localPath(root, row.pod5_dir)
            if (!Files.isDirectory(pod5dir)) error "Not a POD5 directory: ${pod5dir}"
            def stream = Files.walk(pod5dir)
            def pod5s
            try {
                pod5s = stream.filter { Files.isRegularFile(it) && it.fileName.toString().endsWith('.pod5') }
                    .sorted().collect(Collectors.toList())
            } finally { stream.close() }
            if (!pod5s) error "No .pod5 files found under ${pod5dir}"
            if (row.targets_bed?.trim())
                error 'targets_bed is no longer an input: remove that column; inspect inferred_targets.bed after mapping'
            def expected = row.expected_constructs ? row.expected_constructs.split(';', -1).collect { it.trim() } : []
            if (expected.any { !(it ==~ /[A-Za-z0-9][A-Za-z0-9_.-]*/) } || expected.unique(false).size() != expected.size())
                error "Invalid or duplicate expected_constructs for ${row.batch}"
            def meta = [id: row.batch, kit: row.sequencing_kit, expected_constructs: expected]
            tuple(meta, pod5s, localPath(root, row.primer_table), localPath(root, row.reference_fasta),
                  localPath(root, row.basecall_model))
        }
        .collect(flat: false)
        .map { batches ->
            if (!batches) error 'TCR samplesheet is empty'
            def ids = batches.collect { it[0].id }
            if (ids.unique(false).size() != ids.size()) error 'Each batch must have exactly one samplesheet row'
            batches
        }
        .flatMap { it }

    ch_audit = ch_batches.collect(flat: false).map { batches ->
        def entries = []
        def paths = []
        batches.each { meta, pod5s, primers, refs, model ->
            pod5s.each { p ->
                entries << [batch: meta.id, source: p.toString(), kit: meta.kit]
                paths << p
            }
        }
        tuple(entries, paths)
    }
    TCR_POD5_AUDIT(ch_audit, tooling)
    TCR_PREPARE(ch_batches.map { meta, p, primers, refs, model -> tuple(meta, primers, refs) }, tooling)
    TCR_DORADO_BASECALL(
        ch_batches.map { meta, p, primers, refs, model -> tuple(meta, p, model) },
        TCR_POD5_AUDIT.out.report.first(), tooling
    )
    TCR_DORADO_DEMUX(TCR_PREPARE.out.scheme.join(TCR_DORADO_BASECALL.out.bam), tooling)

    ch_wells = TCR_DORADO_DEMUX.out.result.flatMap { meta, demux, scheme ->
        def rows = new JsonSlurper().parseText(demux.resolve('manifest.json').text)
        rows.findAll { it.well != 'unclassified' && it.reads > 0 }.collect { row ->
            def m = [id: "${meta.id}__${row.well}".toString(), batch: meta.id, well: row.well, kit: meta.kit]
            tuple(m, demux.resolve("wells/${row.well}.bam"), scheme.resolve("primers/${row.well}.fasta"),
                  scheme.resolve('reference.fasta'))
        }
    }
    TCR_DORADO_TRIM(ch_wells, settings, tooling)
    TCR_ALIGN(TCR_DORADO_TRIM.out.reads, tooling)
    // Include a scheme marker for EVERY batch, even when it has no assigned reads.
    // Group on batch, not well: a low-depth well cannot independently redefine its target.
    ch_inference = TCR_PREPARE.out.scheme
        .map { meta, scheme -> tuple(meta.id, [kind: 'scheme', meta: meta, scheme: scheme]) }
        .mix(TCR_ALIGN.out.for_qc.map { meta, bam, refs, trim, clean ->
            tuple(meta.batch, [kind: 'well', well: meta.well, bam: bam])
        })
        .groupTuple()
        .map { batch, items ->
            def schemes = items.findAll { it.kind == 'scheme' }
            if (schemes.size() != 1) error "Expected exactly one scheme for batch ${batch}"
            def s = schemes[0]
            def wells = items.findAll { it.kind == 'well' }.sort { it.well }
            tuple(s.meta, s.scheme, wells.collect { it.well }, wells.collect { it.bam })
        }
    TCR_INFER_TARGETS(ch_inference, settings, tooling)
    ch_qc = TCR_ALIGN.out.for_qc
        .map { meta, bam, refs, trim, clean -> tuple(meta.batch, meta, bam, refs, trim, clean) }
        .combine(TCR_INFER_TARGETS.out.result.map { meta, targets -> tuple(meta.id, targets) }, by: 0)
        .map { batch, meta, bam, refs, trim, clean, targets -> tuple(meta, bam, refs, trim, clean, targets) }
    TCR_WELL_QC(ch_qc, settings, tooling)
    TCR_DORADO_POLISH(TCR_WELL_QC.out.passed, models, settings, tooling)
    TCR_REPORT(
        TCR_DORADO_DEMUX.out.result.map { meta, demux, scheme -> demux }.collect().ifEmpty([]),
        TCR_WELL_QC.out.report.map { meta, result -> result }.collect().ifEmpty([]),
        TCR_DORADO_POLISH.out.report.map { meta, result -> result }.collect().ifEmpty([]),
        TCR_INFER_TARGETS.out.result.map { meta, result -> result }.collect().ifEmpty([]),
        tooling
    )

    // A separate helper/channel keeps this optional analysis out of upstream task hashes.
    ch_phylogeny = Channel.empty()
    ch_phylogeny_reports = Channel.empty()
    if (params.tcr_phylogeny) {
        def phylogeny_tool = Channel.value(file("${projectDir}/bin/tcr_pod5_phylogeny.py", checkIfExists: true))
        ch_phylogeny_input = TCR_PREPARE.out.scheme
            .map { meta, scheme -> tuple(meta.id, meta, scheme.resolve('reference.fasta')) }
            .join(TCR_INFER_TARGETS.out.result.map { meta, targets -> tuple(meta.id, targets.resolve('inferred_targets.json')) })
            .map { batch, meta, refs, targets -> tuple(meta, refs, targets) }
            .combine(TCR_REPORT.out.table)
            .combine(TCR_REPORT.out.consensus)
            .combine(TCR_REPORT.out.diagnostic_consensus)
        TCR_PHYLOGENY(ch_phylogeny_input, phylogeny_tool)
        ch_phylogeny = TCR_PHYLOGENY.out.result
        ch_phylogeny_reports = ch_phylogeny.flatMap { meta, result ->
            // SKIPPED analyses have metrics/reasons but deliberately no fabricated tree.
            def names = ['phylogeny.json', 'sequence_metadata.tsv', 'reference_crops.tsv',
                         'excluded_wells.tsv', 'alignment_metrics.tsv', 'tree.svg',
                         'sequences_aligned.fasta', 'tree_input.fasta', 'best_tree.nwk', 'supported_tree.nwk']
                .findAll { Files.isRegularFile(result.resolve(it)) }
            tcrReportFiles("${meta.id}/phylogeny", result, names)
        }
    }

    ch_multiqc = Channel.empty()
    if (!params.skip_multiqc) {
        def report_tools = Channel.value(file("${projectDir}/assets/tcr_pod5/multiqc", checkIfExists: true))
        ch_multiqc_inputs = TCR_POD5_AUDIT.out.report
            .map { p -> tuple('audit/pod5_audit.json', p) }
            .mix(TCR_PREPARE.out.scheme.flatMap { meta, scheme ->
                tcrReportFiles("${meta.id}/scheme/scheme", scheme,
                    ['scheme.json', 'reference.fasta', 'barcodes.toml'])
            })
            .mix(TCR_DORADO_BASECALL.out.provenance.map { p ->
                def batch = new JsonSlurper().parseText(p.text).batch
                if (!(batch ==~ /[A-Za-z0-9][A-Za-z0-9_.-]*/)) error 'Invalid batch in basecall provenance'
                tuple("${batch}/basecalling/basecall_provenance.json".toString(), p)
            })
            .mix(TCR_DORADO_DEMUX.out.result.flatMap { meta, demux, scheme ->
                tcrReportFiles("${meta.id}/demultiplexing/demux", demux,
                    ['manifest.json', 'settings.json', 'dorado_sequencing_summary.txt'])
            })
            .mix(TCR_DORADO_TRIM.out.reads.map { meta, clean, trim, refs ->
                tuple("${meta.batch}/wells/${meta.well}/trimming/trim_stats.json".toString(), trim)
            })
            .mix(TCR_INFER_TARGETS.out.result.flatMap { meta, targets ->
                tcrReportFiles("${meta.id}/target_inference/targets", targets, ['inferred_targets.json'])
            })
            .mix(TCR_WELL_QC.out.report.flatMap { meta, qc ->
                tcrReportFiles("${meta.batch}/wells/${meta.well}/heterogeneity/qc", qc,
                    ['decision.json', 'read_assignments.tsv'])
            })
            .mix(TCR_DORADO_POLISH.out.report.flatMap { meta, polished ->
                tcrReportFiles("${meta.batch}/wells/${meta.well}/consensus/consensus_result", polished,
                    ['decision.json'])
            })
            .mix(TCR_REPORT.out.table.map { p -> tuple('summary/well_summary.tsv', p) })
            .mix(TCR_REPORT.out.json.map { p -> tuple('summary/run_summary.json', p) })
            .mix(TCR_REPORT.out.consensus.map { p -> tuple('summary/accepted_consensus.fasta', p) })
            .mix(TCR_REPORT.out.review_consensus.map { p -> tuple('summary/review_consensus.fasta', p) })
            .mix(TCR_REPORT.out.diagnostic_consensus.map { p -> tuple('summary/diagnostic_consensus.fasta', p) })
            .mix(ch_phylogeny_reports)
            // collect waits for every source, including optional/empty polishing channels.
            .collect(flat: false)
            .map { rows ->
                def ordered = rows.sort { a, b -> a[0] <=> b[0] }
                def destinations = ordered.collect { it[0] }
                if (destinations.unique(false).size() != destinations.size())
                    error 'Duplicate destination in TCR MultiQC inputs'
                tuple(destinations, ordered.collect { it[1] })
            }
        TCR_MULTIQC(ch_multiqc_inputs, report_tools)
        ch_multiqc = TCR_MULTIQC.out.report
    }

    emit:
    inferred_targets = TCR_INFER_TARGETS.out.result
    well_summary = TCR_REPORT.out.table
    consensus = TCR_REPORT.out.consensus
    review_consensus = TCR_REPORT.out.review_consensus
    diagnostic_consensus = TCR_REPORT.out.diagnostic_consensus
    summary = TCR_REPORT.out.json
    phylogeny = ch_phylogeny
    multiqc_report = ch_multiqc
}

// Inactive nf-core template reporting implementation retained for future integration.
// This is reference code only: the active workflow above uses TCR_MULTIQC.
// Adapt its inputs and reporting channels before reusing any of this code.
// /*
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
//     IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
// */
//
// /*
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
//     RUN MAIN WORKFLOW
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
// */
//
// workflow TCRAMPLICON {
//
//     take:
//     ch_samplesheet // channel: samplesheet read in from --input
//     multiqc_config
//     multiqc_logo
//     multiqc_methods_description
//     outdir
//
//     main:
//
//     def ch_versions = channel.empty()
//     def ch_multiqc_files = channel.empty()
//
//     //
//     // Collate and save software versions
//     //
//     def topic_versions = channel.topic("versions")
//         .distinct()
//         .branch { entry ->
//             versions_file: entry instanceof Path
//             versions_tuple: true
//         }
//
//     def topic_versions_string = topic_versions.versions_tuple
//         .map { process, tool, version ->
//             [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
//         }
//         .groupTuple(by:0)
//         .map { process, tool_versions ->
//             tool_versions.unique().sort()
//             "${process}:\n${tool_versions.join('\n')}"
//         }
//
//     def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
//         .mix(topic_versions_string)
//         .collectFile(
//             storeDir: "${outdir}/pipeline_info",
//             name:  'tcramplicon_software_'  + 'mqc_'  + 'versions.yml',
//             sort: true,
//             newLine: true
//         )
//
//     //
//     // MODULE: MultiQC
//     //
//     ch_multiqc_files = ch_multiqc_files.mix(ch_collated_versions)
//     def ch_summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
//     def ch_workflow_summary = channel.value(paramsSummaryMultiqc(ch_summary_params))
//     ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
//     def ch_multiqc_custom_methods_description = multiqc_methods_description
//         ? file(multiqc_methods_description, checkIfExists: true)
//         : file("${projectDir}/assets/methods_description_template.yml", checkIfExists: true)
//     def ch_methods_description = channel.value(methodsDescriptionText(ch_multiqc_custom_methods_description))
//     ch_multiqc_files = ch_multiqc_files.mix(ch_methods_description.collectFile(name: 'methods_description_mqc.yaml', sort: true))
//     MULTIQC(
//         ch_multiqc_files.flatten().collect().map { files ->
//             [
//                 [id: 'tcramplicon'],
//                 files,
//                 multiqc_config
//                     ? file(multiqc_config, checkIfExists: true)
//                     : file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true),
//                 multiqc_logo ? file(multiqc_logo, checkIfExists: true) : [],
//                 [],
//                 [],
//             ]
//         }
//     )
//     emit:multiqc_report = MULTIQC.out.report.map { _meta, report -> [report] }.toList() // channel: /path/to/multiqc_report.html
//     versions       = ch_versions                 // channel: [ path(versions.yml) ]
// }
//
// /*
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
//     THE END
// ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
// */
