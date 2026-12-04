"""Validated Wan 2.2 Animate API-workflow loading and input binding.

The bundled upstream asset is a ComfyUI canvas workflow, not an API prompt.
This module intentionally requires a separately exported API-format prompt
and explicit node/input bindings; it never guesses a conversion from canvas JSON.
"""
from __future__ import annotations

import copy
import json
import re
from pathlib import Path
from typing import Any

DEFAULT_BINDINGS = {
    "video": ("145", "video"),
    "image": ("10", "image"),
    "prompt": ("21", "text"),
}
_SAFE_REF = re.compile(r"^[A-Za-z0-9_.-]{1,160}(?:/[A-Za-z0-9_.-]{1,160})?$")


class WanAPIWorkflowError(ValueError):
    """Raised when an API workflow or its configured bindings are unsafe/invalid."""


def load_api_workflow(path: str | Path) -> dict[str, dict[str, Any]]:
    """Load a ComfyUI API prompt from a server-configured path."""
    source = Path(path).expanduser().resolve()
    try:
        raw = json.loads(source.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise WanAPIWorkflowError(
            "Wan API workflow is not configured or is not valid JSON. "
            "Export the Wan workflow from ComfyUI in API format and configure "
            "GOFLOW_WAN_API_WORKFLOW_PATH."
        ) from exc
    if not isinstance(raw, dict) or not raw or len(raw) > 1000:
        raise WanAPIWorkflowError("Wan API workflow must be a non-empty node map with at most 1000 nodes.")
    workflow: dict[str, dict[str, Any]] = {}
    for node_id, node in raw.items():
        if not isinstance(node_id, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", node_id):
            raise WanAPIWorkflowError("Wan API workflow contains an invalid node ID.")
        if not isinstance(node, dict) or not isinstance(node.get("class_type"), str):
            raise WanAPIWorkflowError(f"Wan API workflow node {node_id} has no class_type.")
        if not isinstance(node.get("inputs"), dict):
            raise WanAPIWorkflowError(f"Wan API workflow node {node_id} has no inputs object.")
        workflow[node_id] = node
    return workflow


def parse_bindings(raw: str | None = None) -> dict[str, tuple[str, str]]:
    """Parse optional JSON semantic bindings; defaults match the pinned template IDs."""
    if not raw:
        return dict(DEFAULT_BINDINGS)
    try:
        value = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise WanAPIWorkflowError("GOFLOW_WAN_API_BINDINGS must be valid JSON.") from exc
    if not isinstance(value, dict):
        raise WanAPIWorkflowError("GOFLOW_WAN_API_BINDINGS must be a JSON object.")
    result = dict(DEFAULT_BINDINGS)
    for semantic in ("video", "image", "prompt"):
        if semantic in value:
            pair = value[semantic]
            if (not isinstance(pair, list) or len(pair) != 2
                    or not all(isinstance(item, (str, int)) for item in pair)):
                raise WanAPIWorkflowError(
                    f"Binding for {semantic} must be [node_id, input_name]."
                )
            result[semantic] = (str(pair[0]), str(pair[1]))
    return result


def bind_wan_animate_inputs(
    workflow: dict[str, dict[str, Any]],
    video_ref: str,
    image_ref: str,
    prompt: str,
    bindings: dict[str, tuple[str, str]] | None = None,
) -> dict[str, dict[str, Any]]:
    """Return a copied API prompt with validated uploaded refs and prompt bound."""
    for label, ref in (("video", video_ref), ("image", image_ref)):
        if not isinstance(ref, str) or not _SAFE_REF.fullmatch(ref) or ".." in ref.split("/"):
            raise WanAPIWorkflowError(f"Invalid ComfyUI {label} reference.")
    if not isinstance(prompt, str) or not prompt.strip() or len(prompt) > 4000:
        raise WanAPIWorkflowError("Prompt must contain 1–4000 characters.")
    if not isinstance(workflow, dict) or not workflow:
        raise WanAPIWorkflowError("Wan API workflow must be a non-empty node map.")
    resolved = bindings or DEFAULT_BINDINGS
    values = {"video": video_ref, "image": image_ref, "prompt": prompt.strip()}
    result = copy.deepcopy(workflow)
    for semantic, value in values.items():
        node_id, input_name = resolved[semantic]
        node = result.get(node_id)
        if not isinstance(node, dict) or not isinstance(node.get("inputs"), dict):
            raise WanAPIWorkflowError(
                f"Configured {semantic} binding references missing API node {node_id}."
            )
        if input_name not in node["inputs"]:
            raise WanAPIWorkflowError(
                f"Configured {semantic} binding references missing input "
                f"{input_name!r} on node {node_id}."
            )
        node["inputs"][input_name] = value
    return result
