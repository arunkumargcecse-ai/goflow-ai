import json
import tempfile
import unittest
from pathlib import Path

from wan_api_workflow import (
    DEFAULT_BINDINGS, WanAPIWorkflowError, bind_wan_animate_inputs,
    load_api_workflow, parse_bindings,
)


class WanAPIWorkflowTests(unittest.TestCase):
    def setUp(self):
        self.workflow = {
            "145": {"class_type": "LoadVideo", "inputs": {"video": "old.mp4"}},
            "10": {"class_type": "LoadImage", "inputs": {"image": "old.png"}},
            "21": {"class_type": "CLIPTextEncode", "inputs": {"text": "old"}},
        }

    def test_binds_uploaded_refs_and_prompt_without_mutating_template(self):
        result = bind_wan_animate_inputs(
            self.workflow, "input/reference.mp4", "input/character.png", "Cinematic motion"
        )
        self.assertEqual(result["145"]["inputs"]["video"], "input/reference.mp4")
        self.assertEqual(result["10"]["inputs"]["image"], "input/character.png")
        self.assertEqual(result["21"]["inputs"]["text"], "Cinematic motion")
        self.assertEqual(self.workflow["145"]["inputs"]["video"], "old.mp4")

    def test_rejects_path_traversal_and_empty_prompt(self):
        with self.assertRaises(WanAPIWorkflowError):
            bind_wan_animate_inputs(self.workflow, "../outside.mp4", "person.png", "Prompt")
        with self.assertRaises(WanAPIWorkflowError):
            bind_wan_animate_inputs(self.workflow, "ref.mp4", "person.png", " ")

    def test_rejects_missing_node_or_input_contract(self):
        with self.assertRaises(WanAPIWorkflowError):
            bind_wan_animate_inputs(self.workflow, "ref.mp4", "person.png", "Prompt",
                                    {"video": ("999", "video"), "image": ("10", "image"),
                                     "prompt": ("21", "text")})
        with self.assertRaises(WanAPIWorkflowError):
            bind_wan_animate_inputs(self.workflow, "ref.mp4", "person.png", "Prompt",
                                    {"video": ("145", "missing"), "image": ("10", "image"),
                                     "prompt": ("21", "text")})

    def test_parses_configured_bindings_and_rejects_invalid_json(self):
        parsed = parse_bindings('{"video":["5","file"],"image":[6,"image"],"prompt":["7","text"]}')
        self.assertEqual(parsed["video"], ("5", "file"))
        self.assertEqual(parsed["image"], ("6", "image"))
        self.assertEqual(parsed["prompt"], ("7", "text"))
        self.assertEqual(parse_bindings(), DEFAULT_BINDINGS)
        with self.assertRaises(WanAPIWorkflowError):
            parse_bindings("{broken")

    def test_loads_api_prompt_and_rejects_canvas_workflow(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "api.json"
            path.write_text(json.dumps(self.workflow), encoding="utf-8")
            self.assertEqual(load_api_workflow(path)["145"]["class_type"], "LoadVideo")
            path.write_text(json.dumps({"nodes": []}), encoding="utf-8")
            with self.assertRaises(WanAPIWorkflowError):
                load_api_workflow(path)


if __name__ == "__main__":
    unittest.main()
