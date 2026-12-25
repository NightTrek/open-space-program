"""Exercise desktop resource collection using local text fixtures only."""
from pathlib import Path
import tempfile
import unittest

from desktop import runtime_files, stage_runtime


class DesktopFiles(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "project"
        self.copy = self.root.parent / "export"
        self.put("project.godot", 'config_version=5\n\n[application]\nrun/main_scene="res://client/new/main.tscn"')
        self.put("export_presets.cfg", '[preset.0]\nname="Linux"')
        self.put("client/new/main.tscn", '[ext_resource path="res://client/new/main.gd" type="Script" id="1"]')
        self.put("client/new/main.gd", 'extends "res://client/window.gd"\nconst C=preload("res://core/craft.gd")')
        self.put("client/window.gd", 'extends Control\n# preload("res://client/old/program.gd")')
        self.put("core/craft.gd", 'extends RefCounted\nconst Q=preload("res://core/orbit.gd")')
        self.put("core/orbit.gd", 'extends RefCounted\nvar sample = load("res://core/craft.gd")')
        self.put("core/orbit.gd.uid", "uid://example")
        self.put("client/old/program.gd", "extends Control")
        self.put("fixtures/test.json", "{}")

    def put(self, name, value):
        file = self.root / name
        file.parent.mkdir(exist_ok=True, parents=True)
        file.write_text(value, encoding="utf-8")

    def test_inheritance_static_loads_cycles_and_resource_uid(self):
        expected = {"client/new/main.tscn", "client/new/main.gd", "client/window.gd", "core/craft.gd",
                    "core/orbit.gd", "core/orbit.gd.uid", "export_presets.cfg", "project.godot"}
        self.assertEqual(set(runtime_files(self.root)), expected)
        stage_runtime(self.root, self.copy)
        self.assertEqual({p.relative_to(self.copy).as_posix() for p in self.copy.rglob("*") if p.is_file()}, expected)
        for name in expected:
            self.assertEqual((self.copy / name).read_bytes(), (self.root / name).read_bytes())

    def test_checkpoint_and_fixtures_are_unrelated_to_startup(self):
        self.put("client/new/flight.save", "not a resource")
        self.put("client/new/.editor-cache", "not a resource")
        self.put("core/orbit.gd", 'const SAMPLE = \'load("res://fixtures/test.json")\'')
        manifest = runtime_files(self.root)
        for name in ("client/new/flight.save", "client/new/.editor-cache", "fixtures/test.json"):
            self.assertNotIn(name, manifest)

    def test_shader_library_is_traced_across_multiple_files(self):
        self.put("client/window.gd", 'const M = preload("res://client/new/surface.gdshader")')
        self.put("client/new/surface.gdshader", 'shader_type sky;\n#include "res://client/rock/main.gdshaderinc"')
        self.put("client/rock/main.gdshaderinc", '#include "colour.gdshaderinc"')
        with self.assertRaisesRegex(ValueError, "client/rock/colour.gdshaderinc"):
            runtime_files(self.root)
        self.put("client/rock/colour.gdshaderinc", '// #include "discard.gdshaderinc"')
        self.put("client/rock/colour.gdshaderinc.uid", "uid://rainbow")
        stage_runtime(self.root, self.copy)
        for dependency in ["main.gdshaderinc", "colour.gdshaderinc", "colour.gdshaderinc.uid"]:
            self.assertTrue((self.copy / "client/rock" / dependency).is_file())

    def test_shader_uses_the_same_runtime_tree_as_scripts(self):
        self.put("client/window.gd", 'const M = preload("res://client/demo.gdshader")')
        for path in ["../../outside", "/outside", "res://tests/private.gdshaderinc"]:
            with self.subTest(path=path):
                self.put("client/demo.gdshader", f'#include "{path}"')
                with self.assertRaises(ValueError):
                    runtime_files(self.root)

    def test_unavailable_dependency_reports_the_resource(self):
        self.put("client/new/main.gd", 'extends "res://client/lost.gd"')
        with self.assertRaisesRegex(ValueError, "client/lost.gd"):
            runtime_files(self.root)

    def test_resource_cannot_escape_runtime_tree(self):
        for name in ("../outside", "client/../../outside", "tests/dev.gd", "/outside", "client/link.gd"):
            with self.subTest(name=name):
                self.put("client/new/main.gd", f'extends "res://{name}"')
                self.put("tests/dev.gd", "extends Control")
                if name == "client/link.gd":
                    (self.root / name).symlink_to(self.root / "tests/dev.gd")
                with self.assertRaises(ValueError):
                    runtime_files(self.root)


if __name__ == "__main__":
    unittest.main()
