"""Code block extraction + project ZIP building from AI markdown responses."""
import io
import re
import zipfile

_FENCE_RE = re.compile(r"```(?P<lang>[^\n`]*)\n(?P<code>.*?)```", re.DOTALL)
_FILE_RE = re.compile(
    r"^\s*(?:#|//|--|/\*|<!--)\s*file:\s*(?P<path>[^\s*]+?)(?:\s*(?:-->|\*/))?\s*$",
    re.IGNORECASE | re.MULTILINE,
)
EXTENSIONS = {
    "python": "py", "javascript": "js", "typescript": "ts", "java": "java", "c": "c",
    "cpp": "cpp", "c++": "cpp", "csharp": "cs", "c#": "cs", "php": "php", "dart": "dart",
    "go": "go", "rust": "rs", "ruby": "rb", "swift": "swift", "kotlin": "kt", "matlab": "m",
    "r": "r", "sql": "sql", "html": "html", "css": "css", "bash": "sh", "shell": "sh", "json": "json",
    "yaml": "yaml", "yml": "yml", "xml": "xml", "markdown": "md",
}


def _safe_relpath(path: str) -> str:
    path = path.replace("\\", "/").lstrip("/")
    parts = [p for p in path.split("/") if p not in ("", ".", "..")]
    return "/".join(parts) or "file.txt"


def extract_code_blocks(content: str) -> list[dict]:
    blocks = []
    for i, match in enumerate(_FENCE_RE.finditer(content or "")):
        lang = match.group("lang").strip().split()[0].lower() if match.group("lang").strip() else ""
        code = match.group("code")
        file_match = _FILE_RE.search(code.splitlines()[0] if code.splitlines() else "")
        path = _safe_relpath(file_match.group("path")) if file_match else None
        if not path:
            ext = EXTENSIONS.get(lang, "txt")
            base = lang or "code"
            path = f"snippet_{i + 1}_{base}.{ext}"
        blocks.append({"index": i, "language": lang, "filename": path, "code": code})
    return blocks


def build_project_zip(content: str) -> bytes:
    blocks = extract_code_blocks(content)
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        used = set()
        for block in blocks:
            name = block["filename"]
            suffix = 2
            while name in used:
                stem, dot, ext = name.rpartition(".")
                name = f"{stem}_{suffix}.{ext}" if dot else f"{name}_{suffix}"
                suffix += 1
            used.add(name)
            zf.writestr(name, block["code"])
        zf.writestr("README_AI_RESPONSE.md", content or "")
    return buf.getvalue()
