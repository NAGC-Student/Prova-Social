"""Command-line interface for Prova Social Corpus."""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from datetime import UTC, datetime
from pathlib import Path

from . import __version__
from .benchmark.runner import run_benchmark, write_report
from .collectors import PolicyError, build_collector, collectable_sources
from .config import Settings
from .logging_utils import configure_logging, get_logger
from .models import (
    CollectionSummary,
    DocumentRef,
    ExamDocument,
    ManifestRecord,
    SourceEntry,
)
from .normalization.pipeline import NormalizationPipeline
from .reports import write_coverage
from .robots import RobotsChecker
from .sources import load_catalog
from .storage import DocumentIndex, RawStore, content_id
from .synthetic import build_synthetic_corpus

log = get_logger(__name__)


def _settings(args: argparse.Namespace) -> Settings:
    root = Path(args.root).resolve() if getattr(args, "root", None) else None
    settings = Settings.from_env(root)
    configure_logging(
        json_logs=bool(getattr(args, "json_logs", False) or settings.json_logs),
        level=10 if getattr(args, "verbose", False) else 20,
    )
    return settings


def _catalog_audit(settings: Settings, live: bool) -> list[dict[str, object]]:
    entries = load_catalog(settings)
    checker = None
    fetcher = None
    if live:
        from .http_client import Fetcher

        fetcher = Fetcher(settings)
        checker = RobotsChecker(fetcher)
    rows: list[dict[str, object]] = []
    try:
        for entry in entries:
            row: dict[str, object] = {
                "id": entry.id,
                "name": entry.name,
                "banca": entry.banca,
                "category": entry.category,
                "collection": entry.collection,
                "robots_decision": entry.robots_decision,
                "redistribution": entry.redistribution,
                "pdf_access": entry.pdf_access,
                "notes": entry.notes,
            }
            if checker and entry.robots_url:
                try:
                    result = checker.check(entry.robots_url)
                    row["robots_live"] = result.decision
                    row["robots_status"] = result.status_code
                    row["robots_detail"] = result.detail
                except Exception as exc:
                    row["robots_live"] = "error"
                    row["robots_detail"] = str(exc)
            rows.append(row)
    finally:
        if fetcher is not None:
            fetcher.close()
    return rows


def _cmd_sources(args: argparse.Namespace, settings: Settings) -> int:
    if args.sources_command == "audit":
        rows = _catalog_audit(settings, args.live)
        if args.json:
            print(json.dumps(rows, ensure_ascii=False, indent=2))
            return 0
        print(f"{'id':<22} {'banca':<12} {'modo':<18} {'robots':<12} {'pdf':<10} {'redist.':<12}")
        print("-" * 92)
        for row in rows:
            print(
                f"{row['id']:<22} {row['banca']:<12} {row['collection']:<18} "
                f"{row['robots_decision']:<12} {row['pdf_access']:<10} {row['redistribution']:<12}"
            )
            if args.live and "robots_live" in row:
                print(
                    f"  robots ao vivo: {row['robots_live']} "
                    f"({row.get('robots_status')}) — {row.get('robots_detail', '')}"
                )
        return 0
    raise SystemExit("unknown sources command")


def _collector_kwargs(entry: SourceEntry, args: argparse.Namespace) -> dict[str, object]:
    if entry.collector == "inep":
        return {"max_years": args.max_years, "max_per_year": args.max_per_year}
    if entry.collector == "fgv":
        return {"max_pages": args.max_pages, "max_per_concurso": args.max_per_concurso}
    if entry.collector == "cebraspe":
        return {"max_events": args.max_events, "max_files": args.max_files}
    if entry.collector == "quadrix":
        return {"max_concursos": args.max_concursos, "max_files": args.max_files}
    return {}


def _cmd_collect(args: argparse.Namespace, settings: Settings) -> int:
    catalog = {entry.id: entry for entry in load_catalog(settings)}
    if "all" in args.source:
        entries = collectable_sources(settings)
    else:
        entries = []
        for source_id in args.source:
            if source_id not in catalog:
                raise SystemExit(f"unknown source: {source_id}")
            entries.append(catalog[source_id])
    summaries: list[CollectionSummary] = []
    for entry in entries:
        if entry.collection in {"manual_only", "not_permitted"}:
            print(f"{entry.id}: {entry.collection}; skipping automated collection", file=sys.stderr)
            continue
        try:
            collector = build_collector(settings, entry, **_collector_kwargs(entry, args))
        except PolicyError as exc:
            print(str(exc), file=sys.stderr)
            continue
        with collector:
            if args.dry_run:
                refs = list(collector.discover())
                print(f"{entry.id}: {len(refs)} documents discovered (dry run)")
                for ref in refs[:10]:
                    print(f"  - {ref.document_type:<8} {ref.title[:80]} {ref.url}")
                if len(refs) > 10:
                    print(f"  ... {len(refs) - 10} more")
                continue
            summary = collector.collect(
                limit=args.limit,
                document_types=set(args.only_type) if args.only_type else None,
            )
            summaries.append(summary)
            print(
                f"{entry.id}: discovered={summary.discovered} downloaded={summary.downloaded} "
                f"duplicates={summary.duplicates} errors={summary.errors}"
            )
    if summaries and args.json:
        print(
            json.dumps([s.model_dump(mode="json") for s in summaries], ensure_ascii=False, indent=2)
        )
    return 0


def _cmd_normalize(args: argparse.Namespace, settings: Settings) -> int:
    pipeline = NormalizationPipeline(settings)
    outputs = pipeline.normalize_all(source_id=args.source, limit=args.limit, force=args.force)
    print(f"normalized {len(outputs)} document(s)")
    if not args.no_associate:
        associations = pipeline.associate_answer_keys()
        print(f"associated {len(associations)} answer-key document(s)")
    return 0


def _cmd_benchmark(args: argparse.Namespace, settings: Settings) -> int:
    ground_truth = Path(args.ground_truth)
    auto = Path(args.auto)
    if not ground_truth.is_absolute():
        ground_truth = settings.root / ground_truth
    if not auto.is_absolute():
        auto = settings.root / auto
    report = run_benchmark(
        ground_truth,
        auto,
        include_automatic_ground_truth=args.include_automatic,
    )
    output = Path(args.output)
    if not output.is_absolute():
        output = settings.root / output
    json_path, markdown_path = write_report(report, output)
    print(f"overall: {report.overall:.4f}" if report.overall is not None else "overall: n/a")
    print(f"documents: {len(report.documents)}")
    print(f"json: {json_path}")
    print(f"markdown: {markdown_path}")
    for warning in report.warnings:
        print(f"warning: {warning}", file=sys.stderr)
    if args.json:
        print(json.dumps(report.model_dump(mode="json"), ensure_ascii=False, indent=2))
    return 0


def _schema_filename(name: str) -> str:
    mappings = {
        "ExamDocument": "exam-document",
        "ManifestRecord": "manifest-record",
        "DocumentRef": "document-ref",
        "SourceEntry": "source-entry",
        "CollectionSummary": "collection-summary",
    }
    return mappings.get(name, name.lower().replace("_", "-")) + ".schema.json"


def _cmd_schema(args: argparse.Namespace, settings: Settings) -> int:
    output_dir = Path(args.output_dir)
    if not output_dir.is_absolute():
        output_dir = settings.root / output_dir
    output_dir.mkdir(parents=True, exist_ok=True)
    models = {
        "ExamDocument": ExamDocument,
        "ManifestRecord": ManifestRecord,
        "DocumentRef": DocumentRef,
        "SourceEntry": SourceEntry,
        "CollectionSummary": CollectionSummary,
    }
    for name, model in models.items():
        path = output_dir / _schema_filename(name)
        schema = model.model_json_schema()
        schema.setdefault("$schema", "https://json-schema.org/draft/2020-12/schema")
        schema.setdefault("title", name)
        path.write_text(json.dumps(schema, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(path)
    return 0


def _cmd_report(args: argparse.Namespace, settings: Settings) -> int:
    if args.report_command == "coverage":
        output = Path(args.output) if args.output else None
        if output is not None and not output.is_absolute():
            output = settings.root / output
        json_path, markdown_path, data = write_coverage(settings, output)
        print(
            f"downloaded={data['totals']['downloaded']} "
            f"provas={data['totals']['provas']} "
            f"normalized={data['totals']['normalized']} "
            f"boards={len(data['boards'])}"
        )
        print(f"json: {json_path}")
        print(f"markdown: {markdown_path}")
        if args.json:
            print(json.dumps(data, ensure_ascii=False, indent=2))
        return 0
    raise SystemExit("unknown report command")


def _cmd_import_local(args: argparse.Namespace, settings: Settings) -> int:
    if not args.attest_legal_access:
        raise SystemExit(
            "import-local requires --attest-legal-access: the operator must confirm "
            "the file was obtained through a permitted channel"
        )
    path = Path(args.file).resolve()
    if not path.exists():
        raise SystemExit(f"file not found: {path}")
    data = path.read_bytes()
    if not data.startswith(b"%PDF"):
        raise SystemExit(f"not a PDF file: {path}")
    catalog = {entry.id: entry for entry in load_catalog(settings)}
    if args.source not in catalog:
        raise SystemExit(f"unknown source: {args.source}")
    entry = catalog[args.source]
    if entry.collection == "not_permitted":
        raise SystemExit(f"{entry.id}: source policy is not_permitted; manual import is blocked")
    sha256 = hashlib.sha256(data).hexdigest()
    document_id = content_id(sha256)
    external_id = args.external_id or f"{entry.id}:{document_id}"
    license_note = args.license_note or (
        "Arquivo importado manualmente pelo operador, que declarou acesso legal. "
        "O repositório não redistribui o documento."
    )
    ref = DocumentRef(
        source_id=entry.id,
        banca=args.banca or entry.banca,
        url=args.url or f"local://{path.name}",
        title=args.title or path.stem,
        external_id=external_id,
        document_type=args.document_type,
        year=args.year,
        concurso=args.concurso,
        cargo=args.cargo,
        group_id=args.group_id,
        landing_url=entry.base_url,
        license_status=args.license_status,
        license_note=license_note,
    )
    store = RawStore(settings)
    record = store.store_file(
        ref,
        path,
        sha256=sha256,
        content_type="application/pdf",
        delete_source=False,
    )
    index = DocumentIndex(settings.manifest_path())
    index.append(record)
    print(f"imported {record.document_id} -> {record.local_path}")
    if not args.no_normalize:
        pipeline = NormalizationPipeline(settings)
        output = pipeline.normalize_record(record, force=True)
        print(f"normalized -> {output}")
        if not args.no_associate:
            associations = pipeline.associate_answer_keys()
            print(f"associated {len(associations)} answer-key document(s)")
    return 0


def _synthetic_record(
    settings: Settings,
    *,
    document_id: str,
    path: Path,
    title: str,
    document_type: str,
    external_id: str,
    sha256: str,
    size: int,
) -> ManifestRecord:
    return ManifestRecord(
        document_id=document_id,
        source_id="synthetic",
        banca="Synthetic",
        title=title,
        url=f"fixture://synthetic/{path.name}",
        sha256=sha256,
        size_bytes=size,
        content_type="application/pdf",
        fetched_at=datetime.now(UTC),
        local_path=str(path.relative_to(settings.root)),
        document_type=document_type,
        year=2026,
        concurso="Fixture de validação",
        group_id="synthetic:2026:fase1",
        external_id=external_id,
        license_status="synthetic",
        license_note="Fixture autoautoral (CC0); não é uma prova real.",
        redistribution="allowed",
    )


def _cmd_demo(args: argparse.Namespace, settings: Settings) -> int:
    fixture = build_synthetic_corpus(
        settings.root / "tests" / "fixtures",
        settings.ground_truth_dir() / "synthetic",
    )
    pipeline = NormalizationPipeline(settings)
    for document_id, path, title, document_type, external_id, ground_truth in (
        (
            "doc_synthetic_exam",
            fixture.exam_pdf,
            "Exame sintético — Prova Social Corpus",
            "prova",
            "synthetic-exam",
            fixture.exam,
        ),
        (
            "doc_synthetic_key",
            fixture.key_pdf,
            "Gabarito sintético — Prova Social Corpus",
            "gabarito",
            "synthetic-key",
            fixture.key,
        ),
    ):
        record = _synthetic_record(
            settings,
            document_id=document_id,
            path=path,
            title=title,
            document_type=document_type,
            external_id=external_id,
            sha256=ground_truth.provenance.sha256,
            size=ground_truth.provenance.size_bytes,
        )
        pipeline.normalize_record(record, force=True)
    associations = pipeline.associate_answer_keys()
    report = run_benchmark(
        settings.ground_truth_dir() / "synthetic",
        settings.normalized_dir(),
    )
    json_path, markdown_path = write_report(report, settings.reports_dir / "synthetic-benchmark")
    print(f"normalized synthetic documents; associations={len(associations)}")
    print(f"overall: {report.overall:.4f}" if report.overall is not None else "overall: n/a")
    print(f"json: {json_path}")
    print(f"markdown: {markdown_path}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="psc",
        description="Coleta, normalização e benchmark de provas brasileiras.",
    )
    parser.add_argument("--root", help="raiz do projeto (padrão: diretório atual)")
    parser.add_argument("--json-logs", action="store_true", help="logs em JSON lines")
    parser.add_argument("-v", "--verbose", action="store_true")
    parser.add_argument("--version", action="version", version=__version__)
    subparsers = parser.add_subparsers(dest="command", required=True)

    sources = subparsers.add_parser("sources", help="auditar o catálogo de fontes")
    sources_sub = sources.add_subparsers(dest="sources_command", required=True)
    audit = sources_sub.add_parser("audit", help="validar o catálogo e, opcionalmente, robots.txt")
    audit.add_argument("--live", action="store_true", help="consultar robots.txt ao vivo")
    audit.add_argument("--json", action="store_true")
    audit.set_defaults(func=_cmd_sources)

    collect = subparsers.add_parser("collect", help="coletar PDFs de fontes permitidas")
    collect.add_argument("--source", action="append", default=None, help="id da fonte ou 'all'")
    collect.add_argument("--limit", type=int, default=50, help="limite por fonte")
    collect.add_argument(
        "--only-type",
        action="append",
        choices=["prova", "gabarito", "unknown"],
        help="coletar apenas um tipo de documento (repetível)",
    )
    collect.add_argument("--dry-run", action="store_true")
    collect.add_argument("--json", action="store_true")
    collect.add_argument("--max-years", type=int, default=4)
    collect.add_argument("--max-per-year", type=int, default=12)
    collect.add_argument("--max-pages", type=int, default=3)
    collect.add_argument("--max-per-concurso", type=int, default=4)
    collect.add_argument("--max-events", type=int, default=6)
    collect.add_argument("--max-files", type=int, default=8)
    collect.add_argument("--max-concursos", type=int, default=5)
    collect.set_defaults(func=_cmd_collect)

    normalize = subparsers.add_parser("normalize", help="normalizar PDFs baixados")
    normalize.add_argument("--source")
    normalize.add_argument("--limit", type=int)
    normalize.add_argument("--force", action="store_true")
    normalize.add_argument("--no-associate", action="store_true")
    normalize.set_defaults(func=_cmd_normalize)

    benchmark = subparsers.add_parser("benchmark", help="comparar extração com ground truth")
    benchmark.add_argument("--ground-truth", default="datasets/ground-truth/reviewed")
    benchmark.add_argument("--auto", default="datasets/normalized/auto")
    benchmark.add_argument("--output", default="reports/benchmark")
    benchmark.add_argument("--include-automatic", action="store_true")
    benchmark.add_argument("--json", action="store_true")
    benchmark.set_defaults(func=_cmd_benchmark)

    schema = subparsers.add_parser("schema", help="exportar JSON Schemas")
    schema_sub = schema.add_subparsers(dest="schema_command", required=True)
    export = schema_sub.add_parser("export", help="exportar os contratos para schemas/")
    export.add_argument("--output-dir", default="schemas")
    export.set_defaults(func=_cmd_schema)

    report = subparsers.add_parser("report", help="relatórios")
    report_sub = report.add_subparsers(dest="report_command", required=True)
    coverage = report_sub.add_parser("coverage", help="cobertura de fontes, documentos e extração")
    coverage.add_argument("--output", default=None)
    coverage.add_argument("--json", action="store_true")
    coverage.set_defaults(func=_cmd_report)

    importer = subparsers.add_parser(
        "import-local", help="importar um PDF obtido legalmente por canal manual"
    )
    importer.add_argument("--source", required=True)
    importer.add_argument("--file", required=True)
    importer.add_argument("--title")
    importer.add_argument("--banca")
    importer.add_argument("--year", type=int)
    importer.add_argument("--concurso")
    importer.add_argument("--cargo")
    importer.add_argument("--group-id")
    importer.add_argument("--external-id")
    importer.add_argument("--url")
    importer.add_argument(
        "--document-type", choices=["prova", "gabarito", "unknown"], default="unknown"
    )
    importer.add_argument(
        "--license-status",
        choices=["public_download", "permission_required", "unknown", "synthetic"],
        default="public_download",
    )
    importer.add_argument("--license-note")
    importer.add_argument("--attest-legal-access", action="store_true")
    importer.add_argument("--no-normalize", action="store_true")
    importer.add_argument("--no-associate", action="store_true")
    importer.set_defaults(func=_cmd_import_local)

    demo = subparsers.add_parser("demo", help="demonstração sintética ponta a ponta")
    demo_sub = demo.add_subparsers(dest="demo_command", required=True)
    synthetic = demo_sub.add_parser(
        "synthetic", help="gerar, normalizar e avaliar o fixture sintético"
    )
    synthetic.set_defaults(func=_cmd_demo)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if getattr(args, "source", None) is None and args.command == "collect":
        args.source = ["all"]
    settings = _settings(args)
    return int(args.func(args, settings))


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
