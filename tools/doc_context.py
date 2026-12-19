#!/usr/bin/env python3
"""Documentation lookup for Vanguard-Expedition.

Given a repository file path or a keyword/symbol, instantly resolves:
  - Nearest governing AGENTS.md rules
  - Authoritative specs and auto-generated docs/development/api/ references (via docs/doc_map.json)
  - Targeted QA gates and commands (via tests/test_map.json)
  - Exact file:line + section heading matches across docs/ for keyword queries

Usage:
  python3 tools/doc_context.py scripts/views/forge/forge_page.gd
  python3 tools/doc_context.py forge_smelt
  python3 tools/doc_context.py --changed
  python3 tools/doc_context.py AudioService --json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import check_docs_health as cdh  # type: ignore

ROOT = Path(__file__).resolve().parents[1]
TEST_MAP_PATH = ROOT / "tests" / "test_map.json"
META_RE = re.compile(r"<!--\s*doc-meta:\s*([^>]+?)-->")
HEADING_RE = re.compile(r"^(#{1,4})\s+(.+?)\s*$")
PATH_EXTS = (".gd", ".py", ".json", ".tscn", ".tres", ".md", ".gdshader", ".cfg", ".yml", ".yaml")

def _normalize_rel(raw: str) -> str:
    clean = raw.strip().replace("\\", "/")
    if clean.startswith("res://"):
        clean = clean[len("res://") :]
    if clean.startswith("./"):
        clean = clean[2:]
    return clean.lstrip("/")


def _is_path_query(query: str, root: Path = ROOT) -> bool:
    rel = _normalize_rel(query)
    if "/" in rel or rel.endswith(PATH_EXTS):
        return True
    return (root / rel).exists()


def _nearest_agents_files(rel: str, root: Path = ROOT) -> list[str]:
    found: list[str] = []
    if (root / "AGENTS.md").is_file():
        found.append("AGENTS.md")
    parts = Path(rel).parts
    for depth in range(1, len(parts)):
        candidate = Path(*parts[:depth]) / "AGENTS.md"
        if (root / candidate).is_file():
            found.append(candidate.as_posix())
    return found


def _matched_qa_gates(rel: str, root: Path = ROOT) -> list[str]:
    map_path = root / "tests" / "test_map.json"
    if not map_path.is_file():
        return []
    raw = json.loads(map_path.read_text(encoding="utf-8"))
    gates: list[str] = []
    seen: set[str] = set()
    for rule in raw.get("rules", []):
        prefixes = rule.get("prefixes", [])
        if any(rel == p or rel.startswith(p) for p in prefixes):
            for gate in rule.get("gates", []):
                if gate not in seen:
                    seen.add(gate)
                    gates.append(gate)
    return gates


def context_for_paths(raw_paths: list[str], root: Path = ROOT) -> dict:
    rels = [_normalize_rel(p) for p in raw_paths if p.strip()]
    agents: list[str] = []
    gates: list[str] = []
    for rel in rels:
        for a in _nearest_agents_files(rel, root):
            if a not in agents:
                agents.append(a)
        for g in _matched_qa_gates(rel, root):
            if g not in gates:
                gates.append(g)

    impacted = cdh.compute_impacted_docs(rels, root)
    api_docs = [d for d in sorted(impacted) if d.startswith("docs/development/api/")]
    spec_docs = [d for d in sorted(impacted) if not d.startswith("docs/development/api/")]

    # Include API doc directly if touching scripts/services/, scripts/contracts/, or actions
    extra_api = {
        "scripts/services/": "docs/development/api/services.md",
        "scripts/contracts/": "docs/development/api/contracts.md",
        "scripts/models/actions/": "docs/development/api/actions.md",
        "tools/content_editor/": "docs/development/api/content-editor-http.md",
    }
    for rel in rels:
        for prefix, doc_path in extra_api.items():
            if rel.startswith(prefix) and (root / doc_path).is_file() and doc_path not in api_docs:
                api_docs.append(doc_path)

    commands = ["python3 tools/run_qa.py --changed"]
    if any(r.startswith(("scripts/services/", "scripts/contracts/", "scripts/models/actions/", "tools/content_editor/")) for r in rels):
        commands.insert(0, "python3 tools/sync_docs_generated.py")
    if any(r.startswith("data/") for r in rels):
        commands.insert(0, "python3 tools/format_data_json.py --check && python3 tools/check_content_pipeline.py")

    return {
        "mode": "path",
        "paths": rels,
        "agents": agents,
        "spec_docs": spec_docs,
        "api_docs": sorted(api_docs),
        "qa_gates": gates,
        "commands": commands,
    }


def search_docs(query: str, root: Path = ROOT, limit: int = 12, include_historical: bool = False) -> dict:
    needle = query.strip()
    needle_low = needle.lower()
    hits: list[dict] = []
    docs_dir = root / "docs"
    if not docs_dir.is_dir():
        return {"mode": "search", "query": needle, "hits": []}

    for md in sorted(docs_dir.rglob("*.md")):
        rel = md.relative_to(root).as_posix()
        text = md.read_text(encoding="utf-8", errors="ignore")
        lines = text.splitlines()
        meta_line = lines[0] if lines else ""
        is_hist = "status=historical" in meta_line
        if is_hist and not include_historical:
            continue

        current_heading = md.stem
        in_fence = False
        for idx, line in enumerate(lines, 1):
            if line.strip().startswith("```"):
                in_fence = not in_fence
            hm = None if in_fence else HEADING_RE.match(line)
            if hm:
                current_heading = hm.group(2).strip()
            if needle_low in line.lower():
                # Priority: docs/development/api/ & heading matches first, then active specs, then glossary/historical
                score = 0
                if rel.startswith("docs/development/api/"):
                    score += 30
                if hm:
                    score += 25
                if f"`{needle}`" in line or f"`{needle}(" in line:
                    score += 20
                if rel == "docs/development/glossary.md":
                    score -= 10
                if is_hist:
                    score -= 30
                snippet = " ".join(line.strip().split())
                if len(snippet) > 120:
                    snippet = snippet[:117] + "..."
                hits.append(
                    {
                        "score": score,
                        "file": rel,
                        "line": idx,
                        "heading": current_heading,
                        "snippet": snippet,
                    }
                )

    # Deduplicate adjacent lines inside same file+heading (keep highest-scoring line per section)
    hits.sort(key=lambda h: (-h["score"], h["file"], h["line"]))
    deduped: list[dict] = []
    seen_sections: set[tuple[str, str]] = set()
    for h in hits:
        key = (h["file"], h["heading"])
        if key in seen_sections:
            continue
        seen_sections.add(key)
        deduped.append({k: v for k, v in h.items() if k != "score"})
        if len(deduped) >= limit:
            break

    return {"mode": "search", "query": needle, "total_matches": len(hits), "hits": deduped}


def _git_changed_paths(root: Path = ROOT) -> list[str]:
    proc = subprocess.run(
        ["git", "status", "--porcelain"],
        cwd=root,
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        return []
    out: list[str] = []
    for line in proc.stdout.splitlines():
        if len(line) < 4:
            continue
        raw = line[3:].strip()
        if " -> " in raw:
            raw = raw.split(" -> ", 1)[1]
        out.append(_normalize_rel(raw))
    return out


def _format_text(payload: dict) -> str:
    if payload["mode"] == "path":
        lines = [f"[DOC CONTEXT] paths: {', '.join(payload['paths'])}"]
        if payload["agents"]:
            lines.append("  AGENTS.md : " + ", ".join(payload["agents"]))
        if payload["spec_docs"]:
            lines.append("  Specs     : " + ", ".join(payload["spec_docs"]))
        if payload["api_docs"]:
            lines.append("  API Refs  : " + ", ".join(payload["api_docs"]))
        if payload["qa_gates"]:
            lines.append("  QA Gates  : " + ", ".join(payload["qa_gates"]))
        if payload["commands"]:
            lines.append("  Verify    : " + " ; ".join(payload["commands"]))
        if not (payload["spec_docs"] or payload["api_docs"]):
            lines.append("  (No mapped doc_map.json entry; consult docs/README.md)")
        return "\n".join(lines)

    hits = payload.get("hits", [])
    lines = [f"[DOC SEARCH] '{payload['query']}' ({len(hits)} section hit(s), {payload.get('total_matches', 0)} raw line match(es))"]
    for h in hits:
        lines.append(f"  - {h['file']}:{h['line']}  [{h['heading']}]  {h['snippet']}")
    if not hits:
        lines.append("  (No matches in active docs; retry with --include-historical or inspect docs/README.md)")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Documentation lookup for repo docs, APIs and QA gates.")
    parser.add_argument("queries", nargs="*", help="File path(s) or a keyword/symbol to search across docs/.")
    parser.add_argument("--changed", action="store_true", help="Resolve context for all currently modified/untracked files.")
    parser.add_argument("--path", action="store_true", help="Force path-lookup mode.")
    parser.add_argument("--search", action="store_true", help="Force keyword-search mode across docs/.")
    parser.add_argument("--limit", type=int, default=12, help="Max section hits in search mode (default: 12).")
    parser.add_argument("--include-historical", action="store_true", help="Include status=historical docs in search.")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON.")
    args = parser.parse_args(argv)

    if args.changed:
        changed = _git_changed_paths(ROOT)
        payload = context_for_paths(changed, ROOT)
    elif not args.queries:
        parser.print_help()
        return 0
    elif args.path or (not args.search and all(_is_path_query(q, ROOT) for q in args.queries)):
        payload = context_for_paths(args.queries, ROOT)
    else:
        payload = search_docs(
            " ".join(args.queries),
            ROOT,
            limit=max(1, args.limit),
            include_historical=args.include_historical,
        )

    if args.json:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    else:
        print(_format_text(payload))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
