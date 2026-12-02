"""Runtime configuration, loaded from environment variables."""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

APP_NAME = "prova-social-corpus"
DEFAULT_UA = "ProvaSocialCorpusBot/0.1 (+research; respectful crawler)"


def _load_dotenv(path: Path) -> None:
    """Tiny .env loader so the CLI does not need python-dotenv.

    Existing process variables always win. Values are not shell-expanded.
    """

    if not path.exists():
        return
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value


def _int_env(name: str, default: int) -> int:
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return default


def _float_env(name: str, default: float) -> float:
    try:
        return float(os.environ.get(name, default))
    except ValueError:
        return default


def _csv_env(name: str) -> tuple[str, ...]:
    raw = os.environ.get(name, "")
    return tuple(part.strip().lower() for part in raw.split(",") if part.strip())


@dataclass(frozen=True)
class Settings:
    root: Path
    data_dir: Path
    sources_dir: Path
    reports_dir: Path
    user_agent: str = DEFAULT_UA
    contact: str = ""
    timeout_seconds: float = 45.0
    rate_limit_seconds: float = 1.5
    max_bytes: int = 50 * 1024 * 1024
    max_retries: int = 2
    tls_insecure_hosts: tuple[str, ...] = field(default_factory=tuple)
    json_logs: bool = False
    table_detection: bool = True
    max_pages_per_document: int = 400

    @classmethod
    def from_env(cls, root: Path | None = None) -> Settings:
        root = Path(root or os.environ.get("PROVA_CORPUS_ROOT") or Path.cwd()).resolve()
        _load_dotenv(root / ".env")
        data_dir = Path(os.environ.get("PROVA_CORPUS_DATA_DIR", "datasets"))
        sources_dir = Path(os.environ.get("PROVA_CORPUS_SOURCES_DIR", "sources"))
        reports_dir = Path(os.environ.get("PROVA_CORPUS_REPORTS_DIR", "reports"))
        if not data_dir.is_absolute():
            data_dir = root / data_dir
        if not sources_dir.is_absolute():
            sources_dir = root / sources_dir
        if not reports_dir.is_absolute():
            reports_dir = root / reports_dir
        return cls(
            root=root,
            data_dir=data_dir,
            sources_dir=sources_dir,
            reports_dir=reports_dir,
            user_agent=os.environ.get("PROVA_CORPUS_USER_AGENT", DEFAULT_UA),
            contact=os.environ.get("PROVA_CORPUS_CONTACT", ""),
            timeout_seconds=_float_env("PROVA_CORPUS_TIMEOUT_SECONDS", 45.0),
            rate_limit_seconds=_float_env("PROVA_CORPUS_RATE_LIMIT_SECONDS", 1.5),
            max_bytes=_int_env("PROVA_CORPUS_MAX_BYTES", 50 * 1024 * 1024),
            max_retries=_int_env("PROVA_CORPUS_MAX_RETRIES", 2),
            tls_insecure_hosts=_csv_env("PROVA_CORPUS_TLS_INSECURE_HOSTS"),
            json_logs=os.environ.get("PROVA_CORPUS_JSON_LOGS", "0") == "1",
            table_detection=os.environ.get("PROVA_CORPUS_TABLE_DETECTION", "1") == "1",
            max_pages_per_document=_int_env("PROVA_CORPUS_MAX_PAGES", 400),
        )

    def manifest_path(self) -> Path:
        return self.data_dir / "manifests" / "documents.jsonl"

    def raw_dir(self) -> Path:
        return self.data_dir / "raw"

    def normalized_dir(self) -> Path:
        return self.data_dir / "normalized" / "auto"

    def ground_truth_dir(self) -> Path:
        return self.data_dir / "ground-truth"

    def ensure_dirs(self) -> None:
        for path in (
            self.data_dir,
            self.raw_dir(),
            self.normalized_dir(),
            self.ground_truth_dir(),
            self.sources_dir,
            self.reports_dir,
        ):
            path.mkdir(parents=True, exist_ok=True)
