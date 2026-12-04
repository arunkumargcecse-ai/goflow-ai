# Wan 2.2 Animate API worker integration

Project VEL keeps the upstream ComfyUI canvas workflow at
`backend/workflows/wan2-2-animate/video_wan2_2_14B_animate.json` for editing.
That file is **not** an API prompt and must not be submitted to `POST /prompt`.

## Prepare the API workflow once a ComfyUI worker is available

1. Open the pinned Wan 2.2 Animate workflow in ComfyUI.
2. Confirm the required custom nodes and model files are installed.
3. Use ComfyUI's **Save (API Format)** workflow action.
4. Place the resulting API JSON on the backend host at a private path, for example
   `/opt/goflow/workflows/wan_animate_api.json`.
5. Configure:
   - `GOFLOW_WAN_API_WORKFLOW_PATH=/opt/goflow/workflows/wan_animate_api.json`
   - Optionally `GOFLOW_WAN_API_BINDINGS={"video":["145","video"],"image":["10","image"],"prompt":["21","text"]}`
6. If the API export uses different node IDs or input names, update the semantic
   bindings to match that exported API JSON. Do not assume canvas IDs and API IDs
   are always identical.

## Submit a shot

Upload the reference video and character image using the existing routes:

- `POST /api/v1/studio/comfy/upload-video`
- `POST /api/v1/studio/comfy/upload-image`

Then call `POST /api/v1/studio/comfy/wan-animate-submit` with the returned
`video_ref`, `image_ref`, and the shot prompt. The endpoint uses the configured
API prompt, validates all bindings, enforces the existing remote GPU budget, and
returns a ComfyUI prompt ID and status URL.

For a saved Creator Studio shot map, the direct execution route is
`POST /api/v1/studio/reference-videos/shot-maps/{map_id}/shots/{shot_index}/submit-wan-animate`.
It resolves the stored reference video and assigned character reference, uploads
both to ComfyUI, builds the shot prompt from the character profile, then submits
the configured API workflow. This is the intended end-to-end shot handoff.

The endpoint does not download models or provision a GPU. A real render is only
verified after ComfyUI completes the job and the output is imported into Creator
Studio. Keep the worker URL on HTTPS when it crosses a public network, and keep
worker credentials in backend environment secrets.
