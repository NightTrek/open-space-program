"""Executable examples for the advisory context map. No engine or network access."""
import json
from pathlib import Path
import tempfile
import unittest

from contexts import Project, references


class ContextTests(unittest.TestCase):
    def setUp(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        self.root = Path(tree.name)
        self.put("core/rail/train.gd", "extends RefCounted")
        self.put("core/rail/wheel.gd", "extends RefCounted")
        self.put("core/freight/bill.gd", 'const Train=preload("res://core/rail/train.gd")')
        self.put("client/rail/panel.gd", 'extends "res://client/rail/widget.gd"')
        self.put("client/rail/widget.gd", "extends Control")
        self.put("core/yard/dispatch.gd", 'extends RefCounted')
        self.context("rail", {"domain": ["core/rail"], "presentation": ["client/rail"]},
                     {"core/rail/train.gd": "Train load"})
        self.context("freight", {"domain": ["core/freight"]}, {"core/freight/bill.gd": "Receipt"})
        self.context("yard", {"application": ["core/yard"]}, consumes={"freight": "Receipt number"})

    def put(self, path, text):
        target = self.root / path
        target.parent.mkdir(exist_ok=True, parents=True)
        target.write_text(text, encoding="utf-8")

    def context(self, name, scopes, api=None, consumes=None):
        data = {"name": name.title(), "owns": "Movements", "terms": {"id": "Stable key"},
                "scopes": scopes, "api": api or {}, "consumes": consumes or {}, "suites": [name]}
        self.put(f"contexts/{name}.json", json.dumps(data))

    def test_static_references_ignore_comments_and_quoted_examples(self):
        self.assertEqual(list(references("""# preload("res://bad.gd")
const Parent = preload ( 'res://core/rail/train.gd' )
const Note = 'load("res://not-code.gd")'
extends "res://core/freight/bill.gd"
var model = load("res://client/rail/model.tscn")
""")), ["core/rail/train.gd", "core/freight/bill.gd", "client/rail/model.tscn"])

    def test_shader_includes_link_domains_and_ignore_comments(self):
        text = """
// #include "ignored.gdshaderinc"
/* comment
#include "res://client/ignored.gdshaderinc"
*/
   #include "res://client/rock/main.gdshaderinc" // hue
/* switch */ #include "../rail/palette.gdshaderinc"
"""
        source = "client/rail/paint.gdshader"
        self.assertEqual(list(references(text, source)),
                         ["client/rock/main.gdshaderinc", "client/rail/palette.gdshaderinc"])
        self.assertEqual(list(references(text, "client/rail/helper.gd")), [])
        self.put(source, text)
        self.put("client/rock/main.gdshaderinc", "// Basalt")
        self.context("rock", {"presentation": ["client/rock"]})
        project = Project(self.root)
        self.assertIn("rock", project.show("rail")["upstream"])
        self.assertIn("client/rock/main.gdshaderinc", project.paths)

    def test_transitive_impact_combines_contracts_and_direct_dependencies(self):
        report = Project(self.root).impact(["core/rail/wheel.gd"])
        self.assertEqual(report["direct"], ["rail"])
        self.assertEqual(report["downstream"], ["freight", "yard"])
        self.assertEqual(report["suites"], ["freight", "rail", "yard"])
        self.assertEqual(report["unassigned"], [])

    def test_prefixes_include_ancestors_and_handle_deleted_files(self):
        project = Project(self.root)
        self.assertEqual(project.impact(["core"])["direct"], ["freight", "rail", "yard"])
        report = project.impact(["core/rails/train.gd", "core/rail/deleted.gd"])
        self.assertEqual(report["direct"], ["rail"])
        self.assertEqual(report["unassigned"], ["core/rails/train.gd"])
        self.assertEqual(project.impact(["contexts/rail.json", "tests/yard.gd"])["direct"], ["rail", "yard"])

    def test_domain_cycles_do_not_break_queries(self):
        self.put("core/rail/wheel.gd", 'const Bill=preload("res://core/freight/bill.gd")')
        project = Project(self.root)
        self.assertEqual(project.audit()["cycles"], [["freight", "rail"]])
        self.assertEqual(project.impact(["core/rail"])["downstream"], ["freight", "yard"])

    def test_ui_can_consume_domain_without_a_domain_cycle(self):
        self.put("client/rail/widget.gd", 'const View = preload("res://core/freight/bill.gd")')
        self.assertEqual(Project(self.root).audit()["cycles"], [])

    def test_report_actual_edges_and_scope_gaps(self):
        self.put("core/freight/direct.gd", 'const Wheel = preload("res://core/rail/wheel.gd")')
        self.put("core/freight/paint.gd", 'var button = load("res://client/rail/widget.gd")')
        self.put("client/extra.gd", "extends Control")
        audit = Project(self.root).audit()
        self.assertEqual(audit["unassigned"], ["client/extra.gd"])
        self.assertEqual(audit["presentation_leaks"],
                         [["core/freight/paint.gd", "client/rail/widget.gd"]])
        self.assertIn(["core/freight/direct.gd", "core/rail/wheel.gd"], audit["internal_reads"])

    def test_two_owners_are_visible_instead_of_one_silently_winning(self):
        self.context("extra", {"application": ["core/rail/train.gd"]})
        project = Project(self.root)
        self.assertEqual(project.audit()["ambiguous"]["core/rail/train.gd"], ["extra", "rail"])
        self.assertEqual(project.impact(["core/rail/train.gd"])["direct"], ["extra", "rail"])

    def test_impact_rejects_external_paths(self):
        with self.assertRaises(ValueError):
            Project(self.root).impact(["../credentials"])
        with self.assertRaises(ValueError):
            Project(self.root).impact(["/tmp/test"])

    def test_missing_consumers_and_missing_api_files_are_diagnostics(self):
        self.context("unused", {"domain": ["core/spare"]}, {"core/spare/a.gd": "Future"},
                     {"absent": "No producer"})
        audit = Project(self.root).audit()
        self.assertIn(["unused", "absent"], audit["unknown_contexts"])
        self.assertIn(["unused", "core/spare/a.gd"], audit["missing_api"])

    def test_test_registration_impact_and_ownership(self):
        manifest = "tests/suites/yard/yard.json"
        self.put(manifest, json.dumps({"suite": "yard", "script": "trips/schedule.gd"}))
        self.put("tests/suites/example.json", json.dumps({"suite": "example", "script": "other.gd"}))
        project = Project(self.root)
        self.assertEqual(project.impact([manifest])["direct"], ["yard"])
        self.assertEqual(project.impact(["tests/trips/schedule.gd"])["direct"], ["yard"])
        self.assertEqual(project.audit()["unregistered_suites"], ["freight", "rail"])
        self.assertEqual(project.audit()["unassigned_suites"], ["example"])


if __name__ == "__main__":
    unittest.main()
