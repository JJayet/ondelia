#!/usr/bin/env python3
"""Carries the entitlements of the app and its extensions through a build signed only at export.

    entitlements.py embed <app>   signs an unsigned app with no certificate, entitlements included
    entitlements.py check <app>   fails unless the app has them, as signed for the App Store

Xcode reads them from the signature of what it exports. The archive has none: to sign it, Xcode
would make a new development certificate on every new machine, and Apple limits how many there are.
"""

import os
import plistlib
import subprocess
import sys

FILES = {
    "io.jayet.Isora": "Ondelia/Resources/Isora.entitlements",
    "io.jayet.Isora.IsoraWidget": "OndeliaWidgetExtension.entitlements",
    "io.jayet.Isora.watchkitapp": "OndeliaWatch Watch App/IsoraWatch.entitlements",
    "io.jayet.Isora.watchkitapp.IsoraWatchWidget": "OndeliaWatchWidget/IsoraWatchWidget.entitlements",
}


def load(path):
    with open(path, "rb") as file:
        return plistlib.load(file)


def bundles(app):
    """The app and all that is in it, the innermost first: signing one seals what it holds."""
    found = [app]
    for folder, names, _ in os.walk(app):
        found += [os.path.join(folder, name) for name in names if name.endswith((".app", ".appex", ".framework"))]
    return sorted(found, key=lambda path: path.count(os.sep), reverse=True)


def wanted(identifier, team):
    """What the entitlements file of a target asks for, with Xcode's variables filled in."""

    def filled(value):
        if isinstance(value, list):
            return [filled(item) for item in value]
        if not isinstance(value, str):
            return value
        value = value.replace("$(TeamIdentifierPrefix)", team + ".").replace("$(CFBundleIdentifier)", identifier)
        if "$(" in value:
            sys.exit(f"{identifier}: do not know how to fill in {value}")
        return value

    if identifier not in FILES:
        sys.exit(f"{identifier}: add its entitlements file to {__file__}")
    return {key: filled(value) for key, value in load(FILES[identifier]).items()}


def embed(app, team):
    for bundle in bundles(app):
        command = ["codesign", "--force", "--sign", "-", "--generate-entitlement-der"]
        if not bundle.endswith(".framework"):
            identifier = load(os.path.join(bundle, "Info.plist"))["CFBundleIdentifier"]
            path = os.path.join(os.environ["RUNNER_TEMP"], identifier + ".entitlements")
            with open(path, "wb") as file:
                plistlib.dump(wanted(identifier, team), file)
            command += ["--entitlements", path]
        subprocess.run(command + [bundle], check=True)


def problems(identifier, signed, team):
    expected = wanted(identifier, team)
    if "aps-environment" in expected:
        expected["aps-environment"] = "production"
    if "com.apple.developer.icloud-services" in expected:
        expected["com.apple.developer.icloud-container-environment"] = "Production"
    for key, value in expected.items():
        has = signed.get(key)
        # Xcode may add to a list, and writes some lists of one as the value alone.
        same = set(value) <= set(has if isinstance(has, list) else [has]) if isinstance(value, list) else (
            has == value or has == [value]
        )
        if not same:
            yield f"{key} is {has}, not {value}"
    if signed.get("get-task-allow"):
        yield "get-task-allow is set: this is a development build"


def check(app, team):
    failed = False
    for bundle in bundles(app):
        if bundle.endswith(".framework"):
            continue
        information = load(os.path.join(bundle, "Info.plist"))
        identifier = information["CFBundleIdentifier"]
        output = subprocess.run(
            ["codesign", "--display", "--entitlements", "-", "--xml", bundle], check=True, capture_output=True
        ).stdout
        found = list(problems(identifier, plistlib.loads(output) if output else {}, team))
        failed = failed or bool(found)
        version = f"{information['CFBundleShortVersionString']} ({information['CFBundleVersion']})"
        print(f"{'✘' if found else '✔'} {identifier} {version}", *found, sep="\n    ")
    if failed:
        sys.exit("Not uploaded: the app would be missing what is listed above.")


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("embed", "check"):
        sys.exit(__doc__)
    {"embed": embed, "check": check}[sys.argv[1]](sys.argv[2].rstrip("/"), load("Config/TestFlight.plist")["teamID"])
