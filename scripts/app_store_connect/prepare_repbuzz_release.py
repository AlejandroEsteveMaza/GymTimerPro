"""Verify and sync the existing RepBuzz iOS 1.3.2 draft localizations."""

import argparse
import json
from pathlib import Path
from uuid import UUID

from update_app_metadata_localizations import API_BASE, AppStoreConnectAPI, build_jwt, parse_payload


APP_ID = "6757653183"
BUNDLE_ID = "alejandroestevemaza.GymTimerPro"
RELEASE_VERSION = "1.3.1"
DRAFT_VERSION = "1.3.2"
RELEASE_STATE = "READY_FOR_DISTRIBUTION"
DRAFT_STATE = "PREPARE_FOR_SUBMISSION"
LOCALES = set("da de-DE en-US es-ES fr-FR hi it ja ko nl-NL no pt-BR pt-PT sv zh-Hans".split())
INFO_FIELDS = ("name", "subtitle")
VERSION_FIELDS = ("description", "keywords", "promotionalText", "whatsNew")
LIMITS = dict(name=30, subtitle=30, keywords=100, promotionalText=170,
              description=4000, whatsNew=4000)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_json(path):
    def unique(pairs):
        data = dict(pairs)
        require(len(data) == len(pairs), f"Duplicate JSON key in {path.name}")
        return data

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def load_candidate():
    root = Path(__file__).resolve().parent
    metadata_file = root / "app_metadata_texts.gymtimerpro.json"
    metadata = read_json(metadata_file)["localizations"]
    notes = read_json(root / "release_notes.1.3.2.json")
    require(set(metadata) == set(notes) == LOCALES, "Expected exactly the 15 configured locales")
    parsed = {row.locale: row for row in parse_payload(str(metadata_file))}
    result = {}
    for locale, source in metadata.items():
        row = parsed[locale]
        result[locale] = dict(name=row.app_name, subtitle=row.subtitle, description=row.description,
                              keywords=row.keywords, promotionalText=row.promotional_text,
                              whatsNew=notes[locale])
        for field, cap in LIMITS.items():
            value = result[locale][field]
            require(isinstance(value, str) and value.strip(), f"{locale}: missing {field}")
            if field != "whatsNew":
                require(value == source[field], f"{locale}: parser changed {field}")
            size = len(value.encode("utf-8")) if field == "keywords" else len(value)
            require(size <= cap, f"{locale}: {field} exceeds {cap}")
    return result


class API:
    """Reuse the configured ASC transport without redirects or mutation retries."""

    def __init__(self):
        self.session = AppStoreConnectAPI(build_jwt()).session

    def get(self, path, params=None):
        response = self.session.get(API_BASE + path, params=params, timeout=30, allow_redirects=False)
        require(response.status_code == 200, f"GET {path}: HTTP {response.status_code}")
        body = response.json()
        require(not (body.get("links") or {}).get("next"), f"Unexpected pagination: {path}")
        return body["data"]

    def patch(self, path, body):
        response = self.session.patch(API_BASE + path, json=body, timeout=30, allow_redirects=False)
        if response.status_code != 200:
            try:
                errors = [item.get("code") for item in response.json().get("errors", [])]
            except (ValueError, AttributeError, TypeError):
                errors = []
            raise ValueError(f"PATCH {path}: HTTP {response.status_code}, codes={errors}")


def resource_id(value):
    require(str(UUID(value)) == value, "Invalid Apple resource ID")
    return value


def one(rows, predicate, label):
    matches = [row for row in rows if predicate(row["attributes"])]
    require(len(matches) == 1, f"Expected exactly one {label}; observed {len(matches)}")
    return matches[0]


def inventory(api, parent_type, parent, row_type):
    path = f"/v1/{parent_type}/{resource_id(parent)}/{row_type}"
    result = {}
    ids = set()
    for row in api.get(path, {"limit": 200}):
        locale = row["attributes"]["locale"]
        row_id = resource_id(row["id"])
        require(locale not in result and row_id not in ids and row["type"] == row_type,
                f"Invalid or duplicate localization: {path}")
        ids.add(row_id)
        result[locale] = row
    require(set(result) == LOCALES, f"Expected 15 existing locales: {path}")
    return result


def snapshot(api, draft_id, info_id):
    root = f"/v1/apps/{APP_ID}"
    require(api.get(root)["attributes"]["bundleId"] == BUNDLE_ID, "Unexpected bundle ID")
    versions = api.get(root + "/appStoreVersions", {"filter[platform]": "IOS", "limit": 200})
    draft = one(versions, lambda a: a["versionString"] == DRAFT_VERSION and a["platform"] == "IOS",
                "RepBuzz iOS 1.3.2 version")
    require(draft["id"] == draft_id and draft["attributes"]["appVersionState"] == DRAFT_STATE
            and draft["attributes"]["releaseType"] == "MANUAL", "Unexpected draft binding or state")
    live = one(versions, lambda a: a["versionString"] == RELEASE_VERSION and a["platform"] == "IOS"
               and a["appVersionState"] == RELEASE_STATE, "released iOS 1.3.1 version")
    infos = api.get(root + "/appInfos", {"limit": 50})
    edit_info = one(infos, lambda a: a["state"] == DRAFT_STATE, "editable app info")
    live_info = one(infos, lambda a: a["state"] == RELEASE_STATE, "released app info")
    require(edit_info["id"] == info_id and live_info["id"] != info_id, "Unexpected app info binding")
    draft_rows = (
        inventory(api, "appInfos", info_id, "appInfoLocalizations"),
        inventory(api, "appStoreVersions", draft_id, "appStoreVersionLocalizations"),
    )
    live_rows = (
        inventory(api, "appInfos", live_info["id"], "appInfoLocalizations"),
        inventory(api, "appStoreVersions", live["id"], "appStoreVersionLocalizations"),
    )
    for editable, released in zip(draft_rows, live_rows):
        require({r["id"] for r in editable.values()}.isdisjoint(r["id"] for r in released.values()),
                "Draft and released localization resources overlap")
    return draft_rows, live_rows


def sync(api, draft_id, info_id, expected, *, apply=False):
    require(set(expected) == LOCALES, "Candidate locale inventory differs")
    before, live_before = snapshot(api, draft_id, info_id)
    for locale, row in live_before[1].items():
        require(row["attributes"].get("promotionalText") == expected[locale]["promotionalText"],
                f"Published promotional text differs: {locale}")
    plan = []
    for rows, fields in zip(before, (INFO_FIELDS, VERSION_FIELDS)):
        for locale, row in sorted(rows.items()):
            changes = {field: expected[locale][field] for field in fields
                       if row["attributes"].get(field) != expected[locale][field]}
            if changes:
                identity = {"type": row["type"], "id": row["id"]}
                plan.append((locale, f"/v1/{identity['type']}/{identity['id']}",
                             {"data": {**identity, "attributes": changes}}))

    if not apply:
        return len(plan), 30 - len(plan)

    failure = None
    written = 0
    for locale, path, body in plan:
        try:
            api.patch(path, body)
            written += 1
        except Exception as error:
            reason = str(error) if isinstance(error, ValueError) else type(error).__name__
            failure = f"Stopped writes at {locale}: {reason}"
            break
    after, live_after = snapshot(api, draft_id, info_id)
    require(live_after == live_before, "Released metadata changed during the operation")
    mismatches = []
    confirmed = 0
    for originals, current, fields in zip(before, after, (INFO_FIELDS, VERSION_FIELDS)):
        for locale, row in current.items():
            old = originals[locale]
            untouched = lambda attrs: {k: v for k, v in attrs.items() if k not in fields}
            require(old["id"] == row["id"] and
                    untouched(old["attributes"]) == untouched(row["attributes"]),
                    f"Unrelated draft fields or localization ID changed: {locale}")
            bad = [field for field in fields if row["attributes"].get(field) != expected[locale][field]]
            if bad:
                mismatches.append(f"{locale} {','.join(bad)}")
            else:
                confirmed += 1
    require(not (failure or mismatches),
            f"{failure or 'Readback differed'}; verified {confirmed}/30 rows; "
            + (f"mismatches: {'; '.join(mismatches)}" if mismatches else "no field mismatches"))
    return written, confirmed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check-local", action="store_true", help="Validate both local JSON files only.")
    mode.add_argument("--apply", action="store_true", help="Patch only the verified draft localizations.")
    mode.add_argument("--verify", action="store_true", help="Fail unless all draft metadata already matches.")
    parser.add_argument("--draft-id", help="Exact Apple ID of the editable iOS 1.3.2 version.")
    parser.add_argument("--app-info-id", help="Exact Apple ID of RepBuzz's editable app info.")
    args = parser.parse_args()
    if args.check_local and (args.draft_id is not None or args.app_info_id is not None):
        parser.error("--check-local does not accept Apple resource IDs.")
    if not args.check_local and not (args.draft_id and args.app_info_id):
        parser.error("--draft-id and --app-info-id are required for Apple operations.")
    try:
        expected = load_candidate()
        if args.check_local:
            print("Validated 15 locales and the limits for all six fields.")
            return
        changes, verified = sync(API(), resource_id(args.draft_id), resource_id(args.app_info_id),
                                 expected, apply=args.apply)
        print(f"Draft app-info and version rows matching all fields: {verified}/30.")
        if args.apply:
            print(f"Patched {changes} draft rows; all released and unrelated fields unchanged.")
        else:
            print(f"{changes} draft rows would need changes. No writes.")
        require(not args.verify or changes == 0, "Draft metadata differs.")
    except Exception as error:
        raise SystemExit(str(error) if isinstance(error, ValueError) else type(error).__name__)


if __name__ == "__main__":
    main()
