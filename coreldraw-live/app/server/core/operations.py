"""Validated, atomic operation engine for live CorelDRAW edits."""

from __future__ import annotations

from typing import Any

from core.coordinates import Bounds, bounds_to_corel, corel_bounds_to_top_left
from tools.text import _get_text_content, _set_text_bold, _set_text_content, _set_text_font, _set_text_size

# CorelDRAW's cdrShapeType. Checked on a live sign package: placed images are 5 and text is 6.
_SHAPE_TYPES = {
    1: "rectangle",
    2: "ellipse",
    3: "curve",
    4: "polygon",
    5: "bitmap",
    6: "text",
    7: "group",
    9: "guideline",
}
_CDR_TEXT_SHAPE = 6


def _safe_attr(obj: Any, name: str, default: Any = None) -> Any:
    try:
        return getattr(obj, name)
    except Exception:
        return default


def resolve_page(doc: Any, page_index: int = 0) -> Any:
    """0 is the page open in CorelDRAW; 1..N a page by number. Shapes on master layers appear on every page."""
    if not page_index:
        return doc.ActivePage
    count = int(doc.Pages.Count)
    if not 1 <= int(page_index) <= count:
        raise ValueError(f"page_index must be 0 (the open page) or 1 to {count}")
    return doc.Pages.Item(int(page_index))


def _shape_bounds(shape: Any, page_height: float) -> Bounds:
    """Top-left bounds from the shape's edges, which don't depend on the document's reference point."""
    left = float(shape.LeftX)
    bottom = float(shape.BottomY)
    width = float(shape.RightX) - left
    height = float(shape.TopY) - bottom
    return corel_bounds_to_top_left(left, bottom, width, height, page_height)


def _find_occurrence(full: str, find: str, occurrence: int) -> int:
    if not find:
        raise ValueError("find must not be empty")
    if occurrence < 1:
        raise ValueError("occurrence counts from 1")
    position = 0
    for _ in range(occurrence):
        index = full.find(find, position)
        if index < 0:
            raise ValueError(f"{find!r} is in the text fewer than {occurrence} time(s)")
        position = index + len(find)
    return index


def _assign_color(color: Any, op: dict[str, Any]) -> None:
    if op.get("rgb") is not None:
        values = op["rgb"]
        if not isinstance(values, list) or len(values) != 3:
            raise ValueError("rgb must be [r, g, b]")
        color.RGBAssign(*[int(v) for v in values])
    elif op.get("cmyk") is not None:
        values = op["cmyk"]
        if not isinstance(values, list) or len(values) != 4:
            raise ValueError("cmyk must be [c, m, y, k]")
        color.CMYKAssign(*[int(v) for v in values])
    else:
        raise ValueError("Give rgb: [r, g, b] or cmyk: [c, m, y, k]")


def _replace_in_text(text: Any, start: int, length: int, new: str) -> None:
    """Replace characters start..start+length of a shape's text, keeping the surrounding formatting and breaks.

    Setting Range.Text over a whole paragraph also deletes the paragraph break after it, so the new text is
    inserted after the old and the old is then deleted. A Story keeps the length it had when fetched, so it is
    fetched again after each change. The result is checked, so a surprise fails the batch (and the batch is
    undone) instead of leaving merged lines behind."""
    full = text.Story.Text
    expected = full[:start] + new + full[start + length:]
    if new:
        text.Story.Range(start, start + length).InsertAfter(new)
    text.Story.Range(start, start + length).Delete()
    result = text.Story.Text
    if result != expected:
        raise RuntimeError(f"CorelDRAW changed more than the replaced text: {result!r}")


def _walk_shapes(shapes: Any, parent_path: list[str] | None = None):
    parent_path = parent_path or []
    for shape in shapes:
        sid = str(_safe_attr(shape, "StaticID", ""))
        yield shape, parent_path
        # Groups
        try:
            nested = shape.Shapes
            if nested and int(nested.Count) > 0:
                yield from _walk_shapes(nested, [*parent_path, sid])
        except Exception:
            pass
        # PowerClip content, if available in this CorelDRAW version.
        try:
            contents = shape.PowerClip.Shapes
            if contents and int(contents.Count) > 0:
                yield from _walk_shapes(contents, [*parent_path, sid, "powerclip"])
        except Exception:
            pass


class ShapeIndex:
    """One-page shape lookup that prefers StaticID and rejects ambiguous names."""

    def __init__(self, page: Any):
        self.by_id: dict[str, Any] = {}
        self.by_name: dict[str, list[Any]] = {}
        for shape, _ in _walk_shapes(page.Shapes):
            self.add(shape)

    def add(self, shape: Any) -> None:
        sid = str(_safe_attr(shape, "StaticID", ""))
        name = str(_safe_attr(shape, "Name", "") or "")
        if sid:
            self.by_id[sid] = shape
        if name:
            self.by_name.setdefault(name, []).append(shape)

    def resolve(self, target: str) -> Any:
        target = str(target)
        if target in self.by_id:
            return self.by_id[target]
        matches = self.by_name.get(target, [])
        if len(matches) == 1:
            return matches[0]
        if len(matches) > 1:
            raise ValueError(f"Ambiguous shape name on active page: {target}")
        raise ValueError(f"Shape not found on active page: {target}")


def _shape_type_name(shape: Any) -> str:
    value = int(_safe_attr(shape, "Type", -1))
    return _SHAPE_TYPES.get(value, f"type_{value}")


def inspect_document_raw(doc: Any, page_index: int = 0, include_shapes: bool = True, max_shapes: int = 1000) -> dict[str, Any]:
    page = resolve_page(doc, page_index)
    page_height = float(page.SizeHeight)
    page_width = float(page.SizeWidth)
    items: list[dict[str, Any]] = []

    if include_shapes:
        for shape, parent_path in _walk_shapes(page.Shapes):
            if len(items) >= max_shapes:
                break
            sid = str(_safe_attr(shape, "StaticID", ""))
            try:
                b = _shape_bounds(shape, page_height)
                bounds = {"x": round(b.x, 3), "y": round(b.y, 3), "width": round(b.width, 3), "height": round(b.height, 3)}
            except Exception:
                bounds = None
            layer = _safe_attr(shape, "Layer", None)
            item: dict[str, Any] = {
                "shape_id": sid,
                "name": str(_safe_attr(shape, "Name", "") or ""),
                "type": _shape_type_name(shape),
                "page": int(page.Index),
                "layer": str(_safe_attr(layer, "Name", "") or ""),
                "parent_path": parent_path,
                "bounds": bounds,
                "locked": bool(_safe_attr(shape, "Locked", False)),
            }
            if bool(_safe_attr(layer, "Master", False)):
                item["master_layer"] = True
            if int(_safe_attr(shape, "Type", -1)) == _CDR_TEXT_SHAPE:
                try:
                    item["text"] = str(shape.Text.Story.Text)
                    item["editable_text"] = True
                except Exception:
                    item["editable_text"] = False
            items.append(item)

    return {
        "name": str(_safe_attr(doc, "FileName", "") or _safe_attr(doc, "Name", "Untitled")),
        "path": str(_safe_attr(doc, "FilePath", "") or ""),
        "modified": bool(_safe_attr(doc, "Modified", False)),
        "pages": int(doc.Pages.Count),
        "current_page": int(page.Index),
        "canvas": {
            "width": round(page_width, 3),
            "height": round(page_height, 3),
            "unit": "mm",
            "coordinate_space": "page_top_left",
        },
        "shape_count_returned": len(items),
        "truncated": include_shapes and len(items) >= max_shapes,
        "shapes": items,
    }


def _target_id(op: dict[str, Any]) -> str:
    target = op.get("target", op.get("shape_id", ""))
    if isinstance(target, dict):
        target = target.get("shape_id") or target.get("name") or ""
    if not target:
        raise ValueError("Operation target must contain shape_id or name")
    return str(target)


def _required_bounds(op: dict[str, Any]) -> Bounds:
    raw = op.get("bounds") or {}
    return Bounds(
        x=float(raw["x"]),
        y=float(raw["y"]),
        width=float(raw["width"]),
        height=float(raw["height"]),
    ).validate()


def apply_operations_raw(doc: Any, operations: list[dict[str, Any]], page_index: int = 0) -> list[dict[str, Any]]:
    if not operations:
        raise ValueError("At least one operation is required")
    if len(operations) > 250:
        raise ValueError("A single transaction supports at most 250 operations")

    page = resolve_page(doc, page_index)
    previous_page = doc.ActivePage
    switched = int(page.Index) != int(previous_page.Index)
    if switched:
        page.Activate()
    results: list[dict[str, Any]] = []
    try:
        _apply_on_page(doc, page, operations, results)
    finally:
        # Leave CorelDRAW on the page the person had open, unless the batch added a page.
        if switched and not any("page_index" in r for r in results):
            try:
                previous_page.Activate()
            except Exception:
                pass
    return results


def _apply_on_page(doc: Any, page: Any, operations: list[dict[str, Any]], results: list[dict[str, Any]]) -> None:
    page_height = float(page.SizeHeight)
    shape_index = ShapeIndex(page)

    for index, op in enumerate(operations):
        name = str(op.get("op", "")).strip().lower()
        if not name:
            raise ValueError(f"Operation {index} is missing 'op'")

        if name == "text.set_content":
            shape = shape_index.resolve(_target_id(op))
            old = _get_text_content(shape.Text)
            _set_text_content(shape.Text, str(op.get("value", "")))
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "old": old})

        elif name == "text.replace":
            shape = shape_index.resolve(_target_id(op))
            text = shape.Text
            find = str(op.get("find", ""))
            new = str(op.get("replace", ""))
            start = _find_occurrence(text.Story.Text, find, int(op.get("occurrence", 1) or 1))
            _replace_in_text(text, start, len(find), new)
            if new and (op.get("rgb") is not None or op.get("cmyk") is not None):
                _assign_color(text.Story.Range(start, start + len(new)).Fill.UniformColor, op)
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "text": text.Story.Text})

        elif name == "text.set_color":
            shape = shape_index.resolve(_target_id(op))
            story = shape.Text.Story
            if op.get("find"):
                find = str(op["find"])
                start = _find_occurrence(story.Text, find, int(op.get("occurrence", 1) or 1))
                target_range = story.Range(start, start + len(find))
            else:
                target_range = story
            _assign_color(target_range.Fill.UniformColor, op)
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID)})

        elif name == "text.set_style":
            shape = shape_index.resolve(_target_id(op))
            text = shape.Text
            if op.get("font_family"):
                _set_text_font(text, str(op["font_family"]))
            if float(op.get("font_size_pt", 0) or 0) > 0:
                _set_text_size(text, float(op["font_size_pt"]))
            if "bold" in op:
                _set_text_bold(text, bool(op["bold"]))
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID)})

        elif name in {"shape.set_bounds", "shape.move", "shape.resize"}:
            shape = shape_index.resolve(_target_id(op))
            current = _shape_bounds(shape, page_height)
            if name == "shape.set_bounds":
                desired = _required_bounds(op)
            elif name == "shape.move":
                desired = Bounds(float(op["x"]), float(op["y"]), current.width, current.height)
            else:
                desired = Bounds(current.x, current.y, float(op["width"]), float(op["height"]))
            left, bottom, _, _ = bounds_to_corel(desired, page_height)
            if (round(desired.width, 6), round(desired.height, 6)) != (round(current.width, 6), round(current.height, 6)):
                shape.SetSize(desired.width, desired.height)
            # Move by the difference from the shape's own edges: SetPosition would depend on the reference point.
            shape.Move(left - float(shape.LeftX), bottom - float(shape.BottomY))
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "bounds": desired.__dict__})

        elif name == "shape.create_rectangle":
            b = _required_bounds(op)
            left, bottom, right, top = bounds_to_corel(b, page_height)
            radius = float(op.get("corner_radius", 0.0) or 0.0)
            shape = page.ActiveLayer.CreateRectangle(left, bottom, right, top, radius, radius, radius, radius)
            shape.Name = str(op.get("name") or f"rect_{shape.StaticID}")
            shape_index.add(shape)
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "name": shape.Name})

        elif name == "text.create_frame":
            b = _required_bounds(op)
            left, bottom, right, top = bounds_to_corel(b, page_height)
            shape = page.ActiveLayer.CreateParagraphText(left, top, right, bottom, str(op.get("text", "")))
            shape.Name = str(op.get("name") or f"text_{shape.StaticID}")
            shape_index.add(shape)
            if op.get("font_family"):
                _set_text_font(shape.Text, str(op["font_family"]))
            if float(op.get("font_size_pt", 0) or 0) > 0:
                _set_text_size(shape.Text, float(op["font_size_pt"]))
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "name": shape.Name})

        elif name in {"fill.set_cmyk", "fill.set_rgb"}:
            shape = shape_index.resolve(_target_id(op))
            if name.endswith("cmyk"):
                values = op.get("value") or op.get("cmyk")
                if not isinstance(values, list) or len(values) != 4:
                    raise ValueError("fill.set_cmyk requires value: [c,m,y,k]")
                shape.Fill.UniformColor.CMYKAssign(*[int(v) for v in values])
            else:
                values = op.get("value") or op.get("rgb")
                if not isinstance(values, list) or len(values) != 3:
                    raise ValueError("fill.set_rgb requires value: [r,g,b]")
                shape.Fill.UniformColor.RGBAssign(*[int(v) for v in values])
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID)})

        elif name == "shape.delete":
            shape = shape_index.resolve(_target_id(op))
            sid = str(shape.StaticID)
            shape.Delete()
            results.append({"index": index, "op": name, "shape_id": sid})

        elif name == "shape.rotate":
            shape = shape_index.resolve(_target_id(op))
            desired = float(op["angle_degrees"])
            current = float(_safe_attr(shape, "RotationAngle", 0.0) or 0.0)
            try:
                shape.Rotate(desired - current)
            except Exception:
                shape.RotationAngle = desired
            results.append({"index": index, "op": name, "shape_id": str(shape.StaticID), "absolute_angle_degrees": desired})

        elif name in {"append_page", "page.append", "page.add", "add_page"}:
            doc.AddPages(1)
            page = doc.Pages.Last
            page.Activate()
            width_mm = float(op.get("width_mm") or op.get("width") or 0.0)
            height_mm = float(op.get("height_mm") or op.get("height") or 0.0)
            if width_mm > 0 and height_mm > 0:
                page.SetSize(width_mm, height_mm)
            page_height = float(page.SizeHeight)
            shape_index = ShapeIndex(page)
            results.append({
                "index": index,
                "op": name,
                "page_index": int(page.Index),
                "total_pages": int(doc.Pages.Count),
                "width_mm": float(page.SizeWidth),
                "height_mm": float(page.SizeHeight),
            })

        else:
            raise ValueError(f"Unsupported operation: {name}")
