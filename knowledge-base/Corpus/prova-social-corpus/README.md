# Prova Social Corpus

Ferramentas locais para catalogar fontes, coletar documentos permitidos,
extrair estrutura de PDFs e medir a qualidade da extração. O corpus é uma
ferramenta de QA e pesquisa; a extração automática não é ground truth e não
autoriza redistribuição.

## Instalação e testes

```bash
python -m pip install -e ".[dev]"
pytest
ruff check .
ruff format --check .
```

The extractor targets PyMuPDF 1.x; `pyproject.toml` caps the dependency below
2.0 because the 2.x release line adds a separate layout/ONNX dependency not
used by this corpus.

## CLI

```bash
psc --help
psc sources audit
psc demo synthetic
```

Use `psc collect --dry-run` para inspecionar descobertas antes de baixar.
Coleta automatizada respeita a política declarada no catálogo e `robots.txt`;
não tenta contornar autenticação, CAPTCHA ou restrições de acesso.

Documentos brutos, extrações automáticas e relatórios locais ficam em
`datasets/` e `reports/`, que são ignorados pelo Git. Antes de importar um
arquivo manualmente, confirme que seu acesso é permitido. Metadados de origem,
licença e redistribuição devem acompanhar cada documento; download público não
significa permissão para republicar.
