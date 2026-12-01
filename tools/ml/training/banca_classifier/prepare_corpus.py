#!/usr/bin/env python3
"""
Prepara o corpus de treino para o classificador de bancas.

Extrai texto de PDFs, aplica normalização determinística (NFC), cria janelas
de entrada consistentes com a inferência Dart (BancaInputWindowBuilder
compartilhado), e produz JSONL para treino/avaliação.

Uso:
  python prepare_corpus.py --manifest MANIFESTO.json --output corpus.jsonl
"""

import argparse
import hashlib
import json
import os
import sys
import unicodedata
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Optional, List, Dict, Any

try:
    import fitz  # PyMuPDF
except ImportError:
    print("Erro: PyMuPDF (fitz) é necessário. Instale com: pip install pymupdf")
    sys.exit(1)


# ---------------------------------------------------------------------------
# Normalização determinística (compartilhada com Dart — BancaTextNormalizer)
# ---------------------------------------------------------------------------
class BancaTextNormalizer:
    """Normalizador independente para o classificador de bancas.

    Usa NFC como forma canônica. Não remove cabeçalhos cegamente; apenas
    normaliza ligaduras, aspas, travessões, espaços invisíveis e caracteres
    de controle. O texto original é preservado.
    """

    _LIGATURES = {
        '\ufb00': 'ff', '\ufb01': 'fi', '\ufb02': 'fl', '\ufb03': 'ffi',
        '\ufb04': 'ffl', '\ufb05': 'st', '\ufb06': 'st', '\u0132': 'IJ',
        '\u0133': 'ij', '\u0152': 'oe', '\u0153': 'OE', '\u00c6': 'AE',
        '\u00e6': 'ae',
    }

    _QUOTES = {
        '\u2018': "'", '\u2019': "'", '\u201a': "'", '\u201b': "'",
        '\u201c': '"', '\u201d': '"', '\u201e': '"', '\u2026': '...',
        '\u2122': 'TM',
    }

    _DASHES = {
        '\u2010': '-', '\u2011': '-', '\u2012': '-', '\u2013': '-',
        '\u2014': '-', '\u2015': '-', '\u2212': '-', '\u2796': '-',
    }

    _SPACES_RE = re_compile = None  # placeholder, definido abaixo

    def __init__(self):
        import re
        self._spaces_re = re.compile(
            r'[\u00a0\u2007\u202f\u2009\u200a\u2002\u2003\u2004\u2005\u2006]'
        )
        self._invisible_re = re.compile(r'[\u200b\u200c\u200d\u2060\ufeff]')
        self._control_re = re.compile(r'[\u0001-\u0008\u000b\f\u000e-\u001f\u007f]')

    @staticmethod
    def _repl_map():
        return {**BancaTextNormalizer._LIGATURES,
                **BancaTextNormalizer._QUOTES,
                **BancaTextNormalizer._DASHES}

    def normalize(self, text: str) -> str:
        """Normalização completa para o classificador (NFC)."""
        text = text.replace('\r\n', '\n').replace('\r', '\n')
        text = text.replace('\u2028', '\n').replace('\u2029', '\n')

        # NFC: forma canônica composta
        text = unicodedata.normalize('NFC', text)

        for k, v in self._repl_map().items():
            text = text.replace(k, v)

        text = text.replace('\u00ad', '')
        text = self._invisible_re.sub('', text)
        text = self._spaces_re.sub(' ', text)
        text = self._control_re.sub('', text)
        text = '\n'.join(line.rstrip() for line in text.split('\n'))
        text = re_sub_nl(text)
        return text.strip()

    def normalize_line(self, line: str) -> str:
        """Normalização leve para uma única linha (análise de regex)."""
        import re
        text = line.lower()
        for k, v in self._repl_map().items():
            text = text.replace(k, v)
        text = text.replace('\u00ad', '')
        text = self._invisible_re.sub('', text)
        text = self._spaces_re.sub(' ', text)
        text = self._control_re.sub('', text)
        text = re.sub(r'[ \t]+', ' ', text).strip()
        return text


def re_sub_nl(text: str) -> str:
    import re
    return re.sub(r'\n{3,}', '\n\n', text)


# ---------------------------------------------------------------------------
# Janela de entrada compartilhada (mesma lógica Dart)
# ---------------------------------------------------------------------------
class BancaInputWindowBuilder:
    """Constrói a janela de texto para o classificador (mesmo código Dart)."""

    def __init__(self, max_pages: int = 5, max_chars: int = 5000):
        self.max_pages = max_pages
        self.max_chars = max_chars

    def build(self, pages: List[str], normalizer=None) -> Dict[str, Any]:
        if normalizer is None:
            normalizer = BancaTextNormalizer().normalize

        buffer: List[str] = []
        pages_used = 0
        chars_used = 0
        stop_reason = 'end_of_document'
        closed = False

        for raw_page in pages:
            if closed:
                break

            normalized = normalizer(raw_page)
            if not normalized or not normalized.strip():
                continue  # pula página vazia

            # Se já atingiu max_chars, encerrar (prioridade: chars)
            if chars_used >= self.max_chars:
                stop_reason = 'chars'
                closed = True
                break

            # Se já atingiu max_pages, encerrar
            if pages_used >= self.max_pages:
                stop_reason = 'pages'
                closed = True
                break

            pages_used += 1

            remaining = self.max_chars - chars_used

            # Separador condicional: SOMENTE se há conteúdo anterior E próximo
            # contribuirá. Conta os code points do separador no limite.
            if buffer and remaining > 0:
                separator = '\n\n'
                sep_cp = len(separator)
                if sep_cp <= remaining:
                    buffer.append(separator)
                    chars_used += sep_cp
                    remaining = self.max_chars - chars_used
                else:
                    # Separador não cabe: encerrar por chars
                    stop_reason = 'chars'
                    closed = True
                    break

            if len(normalized) <= remaining:
                buffer.append(normalized)
                chars_used += len(normalized)
            else:
                # Truncar por code points no meio da página
                truncated = normalized[:remaining]
                buffer.append(truncated)
                chars_used = self.max_chars
                stop_reason = 'chars'
                closed = True
                break

            # Verificar limite de páginas APÓS consumir a página inteira
            if pages_used >= self.max_pages and not closed:
                stop_reason = 'pages'
                closed = True

        if not closed:
            stop_reason = 'end_of_document'

        final_text = ''.join(buffer)
        return {
            'text': final_text,
            'pages_used': pages_used,
            'chars_used': len(final_text),
            'stop_reason': stop_reason,
        }


# ---------------------------------------------------------------------------
# Extração de PDF
# ---------------------------------------------------------------------------
def extract_text_from_pdf(pdf_path: str) -> List[str]:
    """Extrai texto nativo de cada página do PDF."""
    doc = fitz.open(pdf_path)
    pages = []
    for page in doc:
        pages.append(page.get_text('text'))
    doc.close()
    return pages


def compute_sha256(filepath: str) -> str:
    h = hashlib.sha256()
    with open(filepath, 'rb') as f:
        for chunk in iter(lambda: f.read(8192), b''):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# Manifesto e splits
# ---------------------------------------------------------------------------
def load_manifest(manifest_path: str) -> List[Dict]:
    with open(manifest_path, 'r', encoding='utf-8') as f:
        return json.load(f)


def parse_args():
    parser = argparse.ArgumentParser(
        description='Prepara corpus para classificador de bancas')
    parser.add_argument('--manifest', required=True,
                        help='Arquivo JSON com manifesto de fontes')
    parser.add_argument('--output', required=True,
                        help='Arquivo JSONL de saída')
    parser.add_argument('--max-chars', type=int, default=5000,
                        help='Limite de caracteres (code points)')
    parser.add_argument('--max-pages', type=int, default=5,
                        help='Limite de páginas não vazias')
    return parser.parse_args()


def main():
    args = parse_args()
    manifest = load_manifest(args.manifest)
    builder = BancaInputWindowBuilder(
        max_pages=args.max_pages, max_chars=args.max_chars
    )
    normalizer = BancaTextNormalizer().normalize

    output_records = []

    for entry in manifest:
        pdf_path = entry.get('path')
        if not pdf_path or not os.path.exists(pdf_path):
            print(f"Aviso: arquivo não encontrado: {pdf_path}", file=sys.stderr)
            continue

        sha256 = compute_sha256(pdf_path)
        pages = extract_text_from_pdf(pdf_path)

        window = builder.build(pages, normalizer=normalizer)

        label_status = entry.get('label_status', 'unlabeled')
        banca_id = entry.get('banca_id') if label_status == 'confirmed' else None
        exclusion_reason = entry.get('exclusion_reason')

        record = {
            'banca_id': banca_id,
            'label_status': label_status,
            'label_source': entry.get('label_source', 'manual'),
            'year': entry.get('year'),
            'source': entry.get('source', 'fixture'),
            'proof_id': entry.get('proof_id', os.path.basename(pdf_path)),
            'pages_used': window['pages_used'],
            'chars_used': window['chars_used'],
            'stop_reason': window['stop_reason'],
            'sha256': sha256,
            'is_synthetic': entry.get('is_synthetic', False),
            'template_id': entry.get('template_id'),
            'source_group_id': entry.get('source_group_id', sha256),
            'text': window['text'],
        }

        if exclusion_reason:
            record['exclusion_reason'] = exclusion_reason

        output_records.append(record)

    with open(args.output, 'w', encoding='utf-8') as f:
        for record in output_records:
            f.write(json.dumps(record, ensure_ascii=False) + '\n')

    print(f"Processados {len(output_records)} documentos. Saída: {args.output}")


if __name__ == '__main__':
    main()
