"""Writes "FORGE Zdrowie.shortcut": a shortcut that reads Apple Health and opens FORGE with the numbers.

A free Apple account may sign FORGE without HealthKit. The Shortcuts app has its own access, so it can read for FORGE.
Nothing leaves the phone: the only output is a forge:// link. Each line is kind|start|end|value|unit.
The file must be signed on a Mac: shortcuts sign --mode anyone --input X --output Y
"""
import plistlib, sys, uuid

# kind in FORGE, name in Shortcuts, days back, one total for each day
KINDS = [
    ("steps", "Steps", 14, True),
    ("activeEnergy", "Active Calories", 14, True),
    ("basalEnergy", "Resting Calories", 14, True),
    ("distance", "Walking + Running Distance", 14, True),
    ("cycling", "Cycling Distance", 14, True),
    ("restingHeartRate", "Resting Heart Rate", 14, True),
    ("weight", "Weight", 30, False),
    ("bodyFat", "Body Fat Percentage", 30, False),
    ("sleep", "Sleep", 4, False),
]
MARK = "\ufffc"
actions = []


def uid(name):
    return str(uuid.uuid5(uuid.NAMESPACE_URL, "forge-zdrowie/" + name)).upper()


def add(name, **values):
    actions.append({"WFWorkflowActionIdentifier": "is.workflow.actions." + name, "WFWorkflowActionParameters": values})


def text(*parts):
    """A text with variables in it. Offsets count UTF-16 units; everything here is in the basic plane."""
    string, attachments = "", {}
    for part in parts:
        if isinstance(part, str):
            string += part
        else:
            attachments["{%d, 1}" % len(string)] = part
            string += MARK
    return {"Value": {"string": string, "attachmentsByRange": attachments}, "WFSerializationType": "WFTextTokenString"}


def output(name, title):
    return {"Type": "ActionOutput", "OutputUUID": uid(name), "OutputName": title}


def item(prop, *more):
    return {"Type": "Variable", "VariableName": "Repeat Item",
            "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": prop, "PropertyUserInfo": 0}, *more]}


ISO = {"Type": "WFDateFormatVariableAggrandizement", "WFDateFormatStyle": "ISO 8601", "WFISO8601IncludeTime": True}

add("comment", WFCommentActionText="Czyta Apple Zdrowie i otwiera FORGE z tymi liczbami. Nic nie wychodzi poza ten iPhone. Uruchamiaj go przyciskiem w FORGE.")
for kind, label, days, daily in KINDS:
    rows = [
        {"Property": "Type", "Operator": 4, "Bounded": True, "Removable": False,
         "Values": {"Enumeration": {"Value": label, "WFSerializationType": "WFStringSubstitutableState"}}},
        # 1001 = is in the last, unit 16 = days
        {"Property": "Start Date", "Operator": 1001, "Bounded": True, "Removable": True, "Values": {"Number": str(days), "Unit": 16}},
    ]
    add("filter.health.quantity", UUID=uid(kind + "/find"),
        WFContentItemFilter={"Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": False, "WFActionParameterFilterTemplates": rows},
                             "WFSerializationType": "WFContentPredicateTableTemplate"},
        WFContentItemSortProperty="Start Date", WFContentItemSortOrder="Oldest First",
        **({"WFHKSampleFilteringGroupBy": "Day", "WFHKSampleFilteringFillMissing": False} if daily else {}))
    group = uid(kind + "/group")
    add("repeat.each", UUID=uid(kind + "/repeat"), GroupingIdentifier=group, WFControlFlowMode=0,
        WFInput={"Value": output(kind + "/find", "Health Samples"), "WFSerializationType": "WFTextTokenAttachment"})
    parts = [kind + "|", item("Start Date", ISO), "|", item("End Date", ISO), "|", item("Value"), "|"]
    if kind != "sleep":
        parts.append(item("Unit"))
    add("gettext", UUID=uid(kind + "/line"), WFTextActionText=text(*parts))
    add("repeat.each", UUID=uid(kind + "/end"), GroupingIdentifier=group, WFControlFlowMode=2)
lines = []
for kind, *_ in KINDS:
    lines += [output(kind + "/end", "Repeat Results"), "\n"]
add("gettext", UUID=uid("all"), WFTextActionText=text(*lines))
add("urlencode", UUID=uid("encoded"), WFEncodeMode="Encode", WFInput=text(output("all", "Text")))
# The input is a one-time code from FORGE, so that no other link can put numbers into the app.
add("openurl", WFInput=text("forge://zdrowie?k=", {"Type": "ExtensionInput"}, "&d=", output("encoded", "URL Encoded Text")))

workflow = {
    "WFWorkflowActions": actions,
    "WFWorkflowClientVersion": "2607.0.5",
    "WFWorkflowMinimumClientVersion": 900,
    "WFWorkflowMinimumClientVersionString": "900",
    "WFWorkflowHasOutputFallback": False,
    "WFWorkflowHasShortcutInputVariables": True,
    "WFWorkflowIcon": {"WFWorkflowIconStartColor": 4292093695, "WFWorkflowIconGlyphNumber": 59412},
    "WFWorkflowImportQuestions": [],
    "WFWorkflowInputContentItemClasses": ["WFStringContentItem"],
    "WFWorkflowOutputContentItemClasses": [],
    "WFWorkflowTypes": [],
}
with open(sys.argv[1], "wb") as file:
    plistlib.dump(workflow, file, fmt=plistlib.FMT_BINARY)
print(len(actions), "actions")
