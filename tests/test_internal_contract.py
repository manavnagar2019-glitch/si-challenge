import copy
import json
import math
import re
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_DIR = ROOT / "schemas"
FIXTURE_DIR = Path(__file__).with_name("fixtures")


def load_json(path):
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def validator(name):
    schema = load_json(SCHEMA_DIR / name)
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema, format_checker=FormatChecker())


draft_validator = validator("report-draft.schema.json")
submit_validator = validator("report-submit-ready.schema.json")
vision_validator = validator("vision-fragment.schema.json")
EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
PHONE_RE = re.compile(r"^\s*(?:\+?(\d{1,3}))?[-. (]*(\d{3})[-. )]*(\d{3})[-. ]*(\d{4})(?: *x(\d+))?\s*$")
LOCATION_OPTIONS = {
    1048867: "City Property",
    1048868: "City Signs/Meters",
    1048869: "City Traffic Lights/Poles/Boxes",
    1048870: "TDOT State Property/Interstate",
    1048871: "Railroad/Trestle",
    1048872: "US Post Office",
    1048873: "Unknown",
}


def errors(instance, rule):
    return sorted(rule.iter_errors(instance), key=lambda error: list(error.absolute_path))


def expect_valid(name, value, rule):
    found = errors(value, rule)
    assert not found, f"{name}: unexpectedly invalid: {found}"


def expect_invalid(name, value, rule):
    found = errors(value, rule)
    assert found, f"{name}: unexpectedly valid"


def semantic_submit_errors(report):
    found = []
    if report["vlm"]["description"].strip() == "":
        found.append("blank description")

    gps = report["gps"]
    for axis, value, bounds in (
        ("latitude", gps["latitude"], (-90, 90)),
        ("longitude", gps["longitude"], (-180, 180)),
    ):
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            found.append(f"{axis} not numeric")
        elif not math.isfinite(value) or not bounds[0] <= value <= bounds[1]:
            found.append(f"{axis} out of range")

    if not report["locationConfirmed"]:
        found.append("location not confirmed")
    if report["reviewedLocation"]["revision"] != report["locationRevision"]:
        found.append("stale location confirmation")

    option = report["graffitiLocation"]
    if LOCATION_OPTIONS.get(option["id"]) != option["label"]:
        found.append("location option ID/label mismatch")

    if report["anonymous"]:
        citizen = report["citizen"]
        if citizen is not None:
            found.append("anonymous retained contact")
    else:
        citizen = report["citizen"]
        if citizen is None:
            found.append("missing citizen")
        else:
            first = citizen["firstName"].strip()
            last = citizen["lastName"].strip()
            email = citizen["email"].strip()
            phone = citizen["phone"].strip()
            if not first or not last:
                found.append("missing trimmed name")
            if not email and not phone:
                found.append("missing contact channel")
            if email and not EMAIL_RE.fullmatch(email):
                found.append("invalid supplied email")
            if phone and not PHONE_RE.fullmatch(phone):
                found.append("invalid supplied phone")

    if report["acceptedRevision"] is not None and report["acceptedRevision"] != report["draftRevision"]:
        found.append("stale accepted revision")
    return found


def translate(report):
    assert not semantic_submit_errors(report)
    contact = None
    if not report["anonymous"]:
        citizen = report["citizen"]
        contact = {
            "NameFirst": citizen["firstName"].strip(),
            "NameLast": citizen["lastName"].strip(),
            "Email": citizen["email"].strip(),
            "Telephone": citizen["phone"].strip(),
        }
    payload = {
        "AppVersion": 3654,
        "HasLocation": True,
        "Location": {
            "X": report["gps"]["longitude"],
            "Y": report["gps"]["latitude"],
        },
        "IsAnonymous": report["anonymous"],
        "IsPrivate": report["reportPrivacy"],
        "Locale": "en-US",
        "ReportItems": [
            {"Id": 1046187, "Value": "Graffiti Complaint"},
            {
                "Id": report["graffitiLocation"]["id"],
                "Value": report["graffitiLocation"]["label"],
            },
            {"Id": 1046129, "Value": report["vlm"]["description"].strip()},
        ],
        "Contact": contact,
    }
    if report["image"] is not None and report["image"]["uri"]:
        payload["MediaFilePaths"] = []
    return payload


def validate_mapped_payload(payload):
    expected_keys = {
        "AppVersion",
        "HasLocation",
        "Location",
        "IsAnonymous",
        "IsPrivate",
        "Locale",
        "ReportItems",
        "Contact",
    }
    assert set(payload) == expected_keys
    assert payload["AppVersion"] == 3654
    assert payload["HasLocation"] is True
    assert set(payload["Location"]) == {"X", "Y"}
    assert isinstance(payload["Location"]["X"], (int, float))
    assert isinstance(payload["Location"]["Y"], (int, float))
    assert payload["IsAnonymous"] in (True, False)
    assert isinstance(payload["IsPrivate"], bool)
    assert payload["ReportItems"] == [
        {"Id": 1046187, "Value": "Graffiti Complaint"},
        payload["ReportItems"][1],
        {"Id": 1046129, "Value": payload["ReportItems"][2]["Value"]},
    ]
    assert payload["ReportItems"][1]["Id"] in LOCATION_OPTIONS
    assert payload["ReportItems"][1]["Value"] == LOCATION_OPTIONS[payload["ReportItems"][1]["Id"]]
    assert payload["ReportItems"][2]["Value"].strip()
    if payload["IsAnonymous"]:
        assert payload["Contact"] is None
    else:
        assert set(payload["Contact"]) == {"NameFirst", "NameLast", "Email", "Telephone"}


incomplete = load_json(FIXTURE_DIR / "incomplete-draft.json")
expect_valid("incomplete draft", incomplete, draft_validator)
expect_invalid("incomplete draft cannot submit", incomplete, submit_validator)

vision_success = {"description": "A blue and red painted tag on brick."}
expect_valid("successful vision fragment", vision_success, vision_validator)
for unavailable in ({}, {"description": None, "category": "graffiti"}):
    expect_invalid("unsupported vision shape", unavailable, vision_validator)

fixtures = {}
for name in ("valid-anonymous", "valid-email-only", "valid-phone-only", "valid-both-contact"):
    fixture = load_json(FIXTURE_DIR / f"{name}.json")
    fixtures[name] = fixture
    expect_valid(name, fixture, submit_validator)
    assert not semantic_submit_errors(fixture), semantic_submit_errors(fixture)

    payload = translate(fixture)
    validate_mapped_payload(payload)
    if fixture["anonymous"]:
        assert payload["Contact"] is None
        assert fixture["citizen"] is None

for bad in (
    {"firstName": " ", "lastName": "Reporter", "email": "reporter@example.org", "phone": ""},
    {"firstName": "Example", "lastName": " ", "email": "reporter@example.org", "phone": ""},
    {"firstName": "Example", "lastName": "Reporter", "email": "", "phone": ""},
    {"firstName": "Example", "lastName": "Reporter", "email": "not-an-email", "phone": ""},
    {"firstName": "Example", "lastName": "Reporter", "email": "", "phone": "123"},
    {"firstName": "Example", "lastName": "Reporter", "email": "reporter@example.org", "phone": "123"},
    {"firstName": "Example", "lastName": "Reporter", "email": "not-an-email", "phone": "865-555-0100"},
):
    report = copy.deepcopy(fixtures["valid-email-only"])
    report["citizen"] = bad
    assert semantic_submit_errors(report), f"contact case unexpectedly accepted: {bad}"

for description in ("", "   \t"):
    report = copy.deepcopy(fixtures["valid-anonymous"])
    report["vlm"]["description"] = description
    assert "blank description" in semantic_submit_errors(report)

for trash_id, trash_label in (
    (1063426, "Litter"),
    (1046182, "Lot Complaint Overgrown/Trash"),
):
    report = copy.deepcopy(fixtures["valid-anonymous"])
    report["graffitiLocation"] = {"id": trash_id, "label": trash_label}
    expect_invalid("unsupported category/option", report, submit_validator)

for option_id, option_label in LOCATION_OPTIONS.items():
    report = copy.deepcopy(fixtures["valid-anonymous"])
    report["graffitiLocation"] = {"id": option_id, "label": option_label}
    expect_valid("captured location " + str(option_id), report, submit_validator)
    assert not semantic_submit_errors(report)

for bad_option in (
    {"id": 9999999, "label": "Unknown"},
    {"id": 1048873, "label": "Wrong Label"},
):
    report = copy.deepcopy(fixtures["valid-anonymous"])
    report["graffitiLocation"] = bad_option
    expect_invalid("bad location option", report, submit_validator)
    assert semantic_submit_errors(report)

for axis in ("latitude", "longitude"):
    for bad in (None, 91 if axis == "latitude" else 181, float("inf"), float("-inf")):
        report = copy.deepcopy(fixtures["valid-anonymous"])
        report["gps"][axis] = bad
        if bad is None:
            expect_invalid("missing " + axis, report, submit_validator)
        elif isinstance(bad, float) and not math.isfinite(bad):
            assert not isinstance(bad, (str, bool))
            assert "out of range" in " ".join(semantic_submit_errors(report))
        else:
            expect_invalid("range " + axis, report, submit_validator)

report = copy.deepcopy(fixtures["valid-anonymous"])
report["draftRevision"] = 8
report["locationRevision"] = 3
report["reviewedLocation"]["revision"] = 2
assert "stale location confirmation" in semantic_submit_errors(report)

stale = copy.deepcopy(fixtures["valid-anonymous"])
stale["draftRevision"] = 5
stale["acceptedRevision"] = 5
assert "stale accepted revision" not in semantic_submit_errors(stale)
stale["draftRevision"] = 6
assert "stale accepted revision" in semantic_submit_errors(stale)

for report in fixtures.values():
    extra = copy.deepcopy(report)
    extra["unsupported"] = True
    expect_invalid("additionalProperties", extra, submit_validator)

for report in fixtures.values():
    ownership = copy.deepcopy(report)
    ownership["propertyPrivacy"] = "publicProperty"
    expect_invalid("property ownership is not collected", ownership, submit_validator)

unknown_time = copy.deepcopy(fixtures["valid-anonymous"])
unknown_time["capturedAt"] = None
expect_valid("photo without capture time", unknown_time, submit_validator)
validate_mapped_payload(translate(unknown_time))

print("PASS: draft/submit-ready boundary")
print("PASS: no property-ownership field; unknown capture time allowed")
print("PASS: vision description-only fragment")
print("PASS: anonymous, email-only, phone-only, and both-channel contact")
print("PASS: seven graffiti location options")
print("PASS: invalid location and stale confirmation cases")
print("PASS: translation shape accepted by the unchanged mock schema")
