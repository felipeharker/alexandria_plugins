"""Compact, model-friendly MCP surface for safe live CorelDRAW editing."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any, Optional

from core.models import ToolResult
from core.operations import apply_operations_raw, inspect_document_raw, resolve_page
from core.sessions import session_manager
from tools import export as export_tools


def _error(exc: Exception, code: str = "COREL_OPERATION_FAILED") -> ToolResult:
    text = str(exc)
    retryable = any(token in text.lower() for token in ("busy", "timeout", "rejected", "rpc"))
    if "Revision conflict" in text or "changed outside this MCP session" in text:
        code = "REVISION_CONFLICT"
    elif "no longer open" in text:
        code = "DOCUMENT_CLOSED"
    elif "Unknown or expired" in text or "SESSION_NOT_FOUND" in text:
        code = "SESSION_NOT_FOUND"
    return ToolResult.fail(text, code=code, retryable=retryable)


def _validated_destination(
    destination_path: str,
    *,
    suffixes: set[str],
    overwrite: bool,
) -> Path:
    path = Path(destination_path).expanduser()
    if not path.is_absolute():
        raise ValueError("destination_path must be absolute")
    path = path.resolve(strict=False)
    if path.suffix.lower() not in suffixes:
        raise ValueError(f"destination_path must end with one of: {', '.join(sorted(suffixes))}")
    output_root = os.environ.get("COREL_OUTPUT_ROOT", "").strip()
    if output_root:
        root = Path(output_root).expanduser().resolve(strict=False)
        try:
            path.relative_to(root)
        except ValueError as exc:
            raise PermissionError(f"Destination is outside COREL_OUTPUT_ROOT: {root}") from exc
    if path.exists() and not overwrite:
        raise FileExistsError(f"Destination already exists: {path}")
    return path


def _sid(session_id: Optional[str], corel_session: Optional[str]) -> str:
    """Resolve the session: explicit session_id, then the corel_session alias, then the last attached session."""
    return session_manager.resolve_id(session_id or corel_session)


def corel_status() -> ToolResult:
    """Return CorelDRAW connection health and all currently open documents."""
    try:
        docs = session_manager.list_documents()
        return ToolResult.ok("CorelDRAW is connected", connected=True, documents=docs)
    except Exception as exc:
        return _error(exc, "COREL_NOT_CONNECTED")


def list_open_documents() -> ToolResult:
    """List open CorelDRAW documents before choosing one for a live-edit session."""
    try:
        docs = session_manager.list_documents()
        return ToolResult.ok(f"Found {len(docs)} open document(s)", documents=docs)
    except Exception as exc:
        return _error(exc)


def attach_active_document() -> ToolResult:
    """Attach to the document currently active in CorelDRAW; never creates or opens a document."""
    try:
        session = session_manager.attach_active("edit_active")
        return ToolResult.ok("Attached to the active CorelDRAW document", **session.public())
    except Exception as exc:
        return _error(exc, "ATTACH_FAILED")


def attach_open_document(name_or_path: str) -> ToolResult:
    """Attach to a specifically named document that is already open in CorelDRAW."""
    try:
        session = session_manager.attach_by_name(name_or_path, "edit_file")
        return ToolResult.ok("Attached to the requested CorelDRAW document", **session.public())
    except Exception as exc:
        return _error(exc, "ATTACH_FAILED")


def create_new_document(width_mm: float, height_mm: float) -> ToolResult:
    """Explicitly create a blank CorelDRAW document and return its create_new session."""
    try:
        session = session_manager.create_new(width_mm, height_mm)
        return ToolResult.ok("Created a new CorelDRAW document", **session.public())
    except Exception as exc:
        return _error(exc, "CREATE_DOCUMENT_FAILED")


def inspect_document(
    page_index: int = 0,
    include_shapes: bool = True,
    max_shapes: int = 500,
    session_id: Optional[str] = None,
    corel_session: Optional[str] = None,
) -> ToolResult:
    """Inspect one page of the session document: every shape's ID, type, layer and top-left millimetre bounds, and
    the words of each text shape. page_index 0 is the page open in CorelDRAW, 1..N a page by number. Shapes on a
    master layer (title blocks) are listed on every page with master_layer: true."""
    try:
        session_id = _sid(session_id, corel_session)
        payload = session_manager.execute(
            session_id,
            lambda doc: inspect_document_raw(doc, page_index, include_shapes, max_shapes),
            refresh_fingerprint=True,
        )
        return ToolResult.ok("Document inspection complete", **payload)
    except Exception as exc:
        return _error(exc, "INSPECTION_FAILED")


def apply_operations(
    expected_revision: int,
    label: str,
    operations: list[dict[str, Any]],
    page_index: int = 0,
    session_id: Optional[str] = None,
    corel_session: Optional[str] = None,
) -> ToolResult:
    """Apply an atomic, single-undo batch to one page (page_index as in inspect_document); geometry is top-left mm.

    Each operation is {"op": ..., "target": shape_id or unique name, ...}:
    text.set_content {value}; text.replace {find, replace, occurrence?, rgb?|cmyk?} changes one occurrence in
    place, keeping the rest of the text's formatting and line breaks; text.set_color {rgb|cmyk, find?, occurrence?}
    colours the whole text or one occurrence; text.set_style {font_family?, font_size_pt?, bold?};
    text.create_frame {bounds, text, font_family?, font_size_pt?}; shape.set_bounds {bounds}; shape.move {x, y};
    shape.resize {width, height}; shape.rotate {angle_degrees}; shape.create_rectangle {bounds, corner_radius?};
    shape.delete; fill.set_rgb {value}; fill.set_cmyk {value}; page.append {width_mm?, height_mm?}.
    bounds is {x, y, width, height}. A failed operation undoes the whole batch."""
    try:
        session_id = _sid(session_id, corel_session)
        payload = session_manager.execute(
            session_id,
            lambda doc: apply_operations_raw(doc, operations, page_index),
            mutation=True,
            expected_revision=expected_revision,
            label=label or "AI edit",
        )
        return ToolResult.ok(
            f"Applied {len(operations)} operation(s) to the live document",
            operations=payload["result"],
            revision=payload["revision"],
            session=payload["session"],
        )
    except Exception as exc:
        return _error(exc)


def undo_last_edit(session_id: Optional[str] = None, corel_session: Optional[str] = None) -> ToolResult:
    """Undo the latest CorelDRAW command group in the attached document."""
    try:
        session_id = _sid(session_id, corel_session)
        session_manager.execute(
            session_id,
            lambda doc: doc.Undo(),
            mutation=False,
            refresh_fingerprint=True,
        )
        # Undo is itself an external revision change from the agent's perspective.
        session = session_manager.get(session_id)
        session.revision += 1
        return ToolResult.ok("Undid the last CorelDRAW edit", revision=session.revision, session=session.public())
    except Exception as exc:
        return _error(exc, "UNDO_FAILED")


def redo_last_edit(session_id: Optional[str] = None, corel_session: Optional[str] = None) -> ToolResult:
    """Redo the latest undone CorelDRAW command group in the attached document."""
    try:
        session_id = _sid(session_id, corel_session)
        session_manager.execute(
            session_id,
            lambda doc: doc.Redo(),
            mutation=False,
            refresh_fingerprint=True,
        )
        session = session_manager.get(session_id)
        session.revision += 1
        return ToolResult.ok("Redid the last CorelDRAW edit", revision=session.revision, session=session.public())
    except Exception as exc:
        return _error(exc, "REDO_FAILED")


def save_current_document(session_id: Optional[str] = None, corel_session: Optional[str] = None) -> ToolResult:
    """Save to the document's existing path; never performs Save As or invents a filename."""
    try:
        session_id = _sid(session_id, corel_session)
        def _save(doc):
            folder = str(getattr(doc, "FilePath", "") or "")
            name = str(getattr(doc, "FileName", "") or "")
            if not folder or not name:
                raise RuntimeError("DOCUMENT_HAS_NO_PATH: use save_document_as for this new document")
            doc.Save()
            return {"path": str(Path(folder) / name)}

        payload = session_manager.execute(session_id, _save, mutation=False)
        return ToolResult.ok("Saved the current CorelDRAW document", **payload)
    except Exception as exc:
        code = "DOCUMENT_HAS_NO_PATH" if "DOCUMENT_HAS_NO_PATH" in str(exc) else "SAVE_FAILED"
        return _error(exc, code)


def save_document_as(
    destination_path: str,
    overwrite: bool = False,
    session_id: Optional[str] = None,
    corel_session: Optional[str] = None,
) -> ToolResult:
    """Explicitly save the attached document to a new absolute .cdr path."""
    try:
        session_id = _sid(session_id, corel_session)
        path = _validated_destination(
            destination_path,
            suffixes={".cdr"},
            overwrite=overwrite,
        )

        def _save_as(doc):
            path.parent.mkdir(parents=True, exist_ok=True)
            doc.SaveAs(str(path))
            return {"path": str(path)}

        payload = session_manager.execute(session_id, _save_as, mutation=False)
        session = session_manager.get(session_id)
        session.file_path = os.path.normcase(os.path.abspath(str(path)))
        session.document_name = path.name
        return ToolResult.ok("Saved the CorelDRAW document to a new path", **payload)
    except Exception as exc:
        return _error(exc, "SAVE_AS_FAILED")


def render_preview(
    destination_path: str,
    width_px: int = 800,
    overwrite: bool = False,
    page_index: int = 0,
    session_id: Optional[str] = None,
    corel_session: Optional[str] = None,
) -> ToolResult:
    """Render one page (page_index as in inspect_document) to a PNG without saving or changing the CDR file."""
    try:
        session_id = _sid(session_id, corel_session)
        path = _validated_destination(
            destination_path,
            suffixes={".png"},
            overwrite=overwrite,
        )

        def _preview(doc):
            previous_page = doc.ActivePage
            page = resolve_page(doc, page_index)
            switched = int(page.Index) != int(previous_page.Index)
            if switched:
                page.Activate()
            try:
                result = export_tools.export_preview_png(str(path), width_px=width_px)
            finally:
                if switched:
                    previous_page.Activate()
            if not result.success:
                raise RuntimeError(result.error or "Preview export failed")
            return result.data or {"path": str(path)}

        payload = session_manager.execute(
            session_id,
            _preview,
            mutation=False,
            timeout=300.0,
        )
        return ToolResult.ok("Rendered a preview of the live document", **payload)
    except Exception as exc:
        return _error(exc, "PREVIEW_FAILED")


def export_document(
    format: str,
    destination_path: str,
    dpi: int = 300,
    overwrite: bool = False,
    session_id: Optional[str] = None,
    corel_session: Optional[str] = None,
) -> ToolResult:
    """Export the attached document as pdf, dxf, svg, png, or jpeg without changing its CDR path."""
    try:
        session_id = _sid(session_id, corel_session)
        fmt = format.strip().lower()
        allowed = {"pdf", "dxf", "svg", "png", "jpeg", "jpg"}
        if fmt not in allowed:
            raise ValueError(f"Unsupported export format: {fmt}")
        expected_suffix = ".jpg" if fmt == "jpg" else f".{fmt}"
        accepted_suffixes = {expected_suffix}
        if fmt in {"jpeg", "jpg"}:
            accepted_suffixes = {".jpg", ".jpeg"}
        path = _validated_destination(
            destination_path,
            suffixes=accepted_suffixes,
            overwrite=overwrite,
        )

        def _export(doc):
            if fmt == "pdf":
                result = export_tools.export_pdf(str(path))
            elif fmt == "dxf":
                result = export_tools.export_dxf(str(path))
            elif fmt == "svg":
                result = export_tools.export_svg(str(path))
            elif fmt == "png":
                result = export_tools.export_png(str(path), dpi=dpi)
            else:
                result = export_tools.export_jpeg(str(path), dpi=dpi)
            if not result.success:
                raise RuntimeError(result.error or f"{fmt} export failed")
            return result.data or {"path": str(path), "format": fmt}

        payload = session_manager.execute(
            session_id,
            _export,
            mutation=False,
            timeout=300.0,
        )
        return ToolResult.ok(f"Exported the live document as {fmt}", **payload)
    except Exception as exc:
        return _error(exc, "EXPORT_FAILED")


def detach_document(session_id: Optional[str] = None, corel_session: Optional[str] = None) -> ToolResult:
    """End an MCP document session without closing or saving the CorelDRAW document."""
    try:
        session_id = _sid(session_id, corel_session)
        session_manager.get(session_id)
        session_manager.detach(session_id)
        return ToolResult.ok("Detached the live-edit session; CorelDRAW remains open")
    except Exception as exc:
        return _error(exc, "SESSION_NOT_FOUND")
