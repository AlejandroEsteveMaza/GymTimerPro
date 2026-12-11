import contextlib
import copy
import io
import unittest
from unittest.mock import patch

import prepare_repbuzz_release as release


LIVE = "10000000-0000-0000-0000-000000000001"
DRAFT = "10000000-0000-0000-0000-000000000002"
LIVE_INFO = "10000000-0000-0000-0000-000000000003"
DRAFT_INFO = "10000000-0000-0000-0000-000000000004"


class FixtureAPI:
    def __init__(self, desired):
        state = "PREPARE_FOR_SUBMISSION"
        live_state = "READY_FOR_DISTRIBUTION"
        root = f"/v1/apps/{release.APP_ID}"
        self.data = {
            root: {"attributes": {"bundleId": release.BUNDLE_ID}},
            root + "/appStoreVersions": [
                {"id": LIVE, "attributes": {"versionString": "1.3.1", "platform": "IOS",
                                             "appVersionState": live_state}},
                {"id": DRAFT, "attributes": {"versionString": "1.3.2", "platform": "IOS",
                                              "appVersionState": state, "releaseType": "MANUAL"}},
            ],
            root + "/appInfos": [{"id": LIVE_INFO, "attributes": {"state": live_state}},
                                  {"id": DRAFT_INFO, "attributes": {"state": state}}],
        }
        self.rows = {}
        self.writes = []
        for parent_type, parents, row_type, fields in (
            ("appInfos", (LIVE_INFO, DRAFT_INFO), "appInfoLocalizations",
             ("name", "subtitle", "privacyPolicyUrl")),
            ("appStoreVersions", (LIVE, DRAFT), "appStoreVersionLocalizations",
             ("description", "keywords", "promotionalText", "whatsNew", "supportUrl")),
        ):
            for parent in parents:
                loc = []
                for locale in sorted(desired):
                    attrs = dict.fromkeys(fields, "unchanged")
                    attrs["locale"] = locale
                    if "promotionalText" in attrs:
                        attrs["promotionalText"] = desired[locale]["promotionalText"]
                    rid = f"20000000-0000-0000-0000-{len(self.rows) + 1:012d}"
                    row = {"type": row_type, "id": rid, "attributes": attrs}
                    self.rows[f"/v1/{row_type}/{rid}"] = row
                    loc.append(row)
                self.data[f"/v1/{parent_type}/{parent}/{row_type}"] = loc

    def get(self, path, params=None):
        return copy.deepcopy(self.data[path])

    def patch(self, path, body):
        self.writes.append((path, copy.deepcopy(body)))
        self.rows[path]["attributes"].update(body["data"]["attributes"])


class ReleaseMetadataTests(unittest.TestCase):
    def setUp(self):
        self.desired = release.load_candidate()
        self.api = FixtureAPI(self.desired)

    def test_exact_draft_scope_and_readback(self):
        self.assertEqual(len(self.desired), 15)
        self.assertTrue(all(row["whatsNew"] for row in self.desired.values()))
        before = copy.deepcopy(self.api.data)
        self.assertEqual(release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True), (30, 30))
        for path, body in self.api.writes:
            row = body["data"]
            attrs = row["attributes"]
            keys = ({"name", "subtitle"} if row["type"] == "appInfoLocalizations"
                    else {"keywords", "description", "whatsNew"})
            self.assertEqual(set(attrs), keys)
            self.assertNotIn(row["id"], [
                r["id"]
                for key in (f"/v1/appInfos/{LIVE_INFO}/appInfoLocalizations",
                            f"/v1/appStoreVersions/{LIVE}/appStoreVersionLocalizations")
                for r in before[key]
            ])
        self.assertEqual(release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True), (0, 30))

    def test_wrong_binding_and_missing_locales_refuse_before_write(self):
        with self.assertRaises(ValueError):
            release.sync(self.api, DRAFT, LIVE_INFO, self.desired, apply=True)
        self.api.data[f"/v1/appInfos/{DRAFT_INFO}/appInfoLocalizations"].pop()
        with self.assertRaises(ValueError):
            release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True)
        self.assertEqual(self.api.writes, [])

    def test_dry_run_and_released_promotion_drift(self):
        self.assertEqual(release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=False), (30, 0))
        self.api.data[f"/v1/appStoreVersions/{LIVE}/appStoreVersionLocalizations"][0]["attributes"][
            "promotionalText"
        ] = "Other operator changed the published listing"
        with self.assertRaises(ValueError):
            release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True)
        self.assertEqual(self.api.writes, [])

    def test_readback_detects_unrelated_edit(self):
        patch = self.api.patch

        def patch_with_drift(path, body):
            patch(path, body)
            self.api.rows[path]["attributes"]["supportUrl"] = "unexpected change"

        self.api.patch = patch_with_drift
        with self.assertRaises(ValueError):
            release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True)

    def test_local_check_rejects_explicit_apple_binding(self):
        for flag, value in (("--draft-id", DRAFT), ("--app-info-id", DRAFT_INFO)):
            with self.subTest(flag=flag), \
                    patch("sys.argv", ["prepare_repbuzz_release.py", "--check-local", flag, value]), \
                    patch.object(release, "API") as transport, \
                    contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as exc:
                    release.main()
                self.assertEqual(exc.exception.code, 2)
                transport.assert_not_called()

    def test_exact_subtitle_readback_rejects_one_character_drift(self):
        info = f"/v1/appInfos/{DRAFT_INFO}/appInfoLocalizations"
        target = next(row for row in self.api.data[info] if row["attributes"]["locale"] == "da")
        original_patch = self.api.patch

        def write_then_drift(path, body):
            original_patch(path, body)
            if self.api.rows[path] is target:
                target["attributes"]["subtitle"] += "!"

        self.api.patch = write_then_drift
        with self.assertRaisesRegex(
            ValueError, r"^Readback differed; verified 29/30 rows; mismatches: da subtitle$"
        ):
            release.sync(self.api, DRAFT, DRAFT_INFO, self.desired, apply=True)
