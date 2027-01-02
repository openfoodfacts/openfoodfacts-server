"""Regression tests for the CI JUnit summary script (stdlib only)."""

import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from summarize_test_results import (
    TestCaseResult,
    TestSummary,
    build_summary,
    emit_github_annotations,
    parse_junit_xml,
)


def junit_xml(cases):
    """Build a minimal yath-shaped JUnit XML document."""
    testcases = "".join(
        f'<testcase name="{name}" classname="{classname}" time="{time}">'
        f"{body}</testcase>"
        for name, classname, time, body in cases
    )
    return f'<testsuites><testsuite name="suite">{testcases}</testsuite></testsuites>'


class TestSummarizeTestResults(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.outputs = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def write_output(self, filename, cases):
        (self.outputs / filename).write_text(junit_xml(cases), encoding="utf-8")

    def test_group_summary_only_reads_that_groups_junit_file(self):
        self.write_output("junit.xml", [("full suite test", "tests_integration_all_t", "1.0", "")])
        self.write_output(
            "junit_group_1.xml",
            [
                ("group one test", "tests_integration_one_t", "2.0", ""),
                ("Tear down.", "tests_integration_one_t", "0.1", ""),
            ],
        )

        summary = build_summary(self.outputs, "integration", "1")

        self.assertEqual(summary.total, 1)
        self.assertEqual([case.name for case in summary.cases], ["group one test"])

    def test_teardown_is_not_counted_as_a_test(self):
        self.write_output(
            "junit_group_1.xml",
            [
                ("real test", "tests_unit_example_t", "0.5", ""),
                ("Tear down.", "tests_unit_example_t", "0.2", ""),
            ],
        )

        cases = parse_junit_xml(self.outputs / "junit_group_1.xml")

        self.assertEqual([case.name for case in cases], ["real test"])

    def test_annotation_uses_the_real_test_file_path(self):
        summary = TestSummary(test_type="integration", group="1")
        summary.cases.append(
            TestCaseResult(
                name="failing test",
                classname="tests_integration_facets_t",
                time=0.1,
                status="failed",
                message="not ok",
            )
        )
        output = io.StringIO()

        with contextlib.redirect_stdout(output):
            emit_github_annotations(summary)

        self.assertIn(
            "::error file=tests/integration/facets.t,title=Test Failed: failing test::not ok",
            output.getvalue(),
        )

    def test_annotation_omits_file_when_classname_cannot_be_resolved(self):
        summary = TestSummary(test_type="integration", group="1")
        summary.cases.append(
            TestCaseResult(
                name="failing test",
                classname="unknown_test_file",
                time=0.1,
                status="error",
                message="boom",
            )
        )
        output = io.StringIO()

        with contextlib.redirect_stdout(output):
            emit_github_annotations(summary)

        self.assertIn("::error title=Test Failed: failing test::boom", output.getvalue())


if __name__ == "__main__":
    unittest.main()
