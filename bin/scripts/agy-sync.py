#!/usr/bin/env python3

import json
import os
from pathlib import Path
import shutil
import subprocess

DEFAULT_PILOT_MODEL = "Gemini 4 Carbon (High)"
DEFAULT_ALLOWED_PERMISSIONS = [
    "command(iac)",
    "command(regex:IAC_NAME=[^ ]+ iac .*)",
    "command(dv)",
    "command(ct)",
    "command(codehealth)",
    "command(lockstep)",
    "command(just)",
    "command(head)",
    "command(ls)",
    "command(agy)",
    "read_file(/nix)",
    "read_file(/etc/profiles)",
    "read_file(/Users/jamiepond/.config/claude/memory)",
    "read_file(/Users/jamiepond/.config/claude/pond-app-docs.md)",
    "read_url(antigravity.google)",
]


def createHardLinkOrCopy(source: Path, destination: Path) -> None:
    try:
        os.link(source, destination)
    except OSError:
        shutil.copy2(source, destination)


def linkFile(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and destination.samefile(source):
        return
    if destination.exists() or destination.is_symlink():
        destination.unlink()
    if os.name == "nt":
        createHardLinkOrCopy(source, destination)
    else:
        destination.symlink_to(source)


def clearDirectoryLinkTarget(destination: Path) -> None:
    if destination.is_symlink():
        destination.unlink()
        return
    if destination.is_dir():
        if any(destination.iterdir()):
            raise SystemExit(
                f"Refusing to replace non-empty directory with link: {destination}"
            )
        destination.rmdir()
        return
    if destination.exists():
        destination.unlink()


def createDirectoryLink(source: Path, destination: Path) -> None:
    if os.name == "nt":
        subprocess.run(
            ["cmd", "/c", "mklink", "/J", str(destination), str(source)], check=True
        )
    else:
        destination.symlink_to(source, target_is_directory=True)


def linkDirectory(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and destination.samefile(source):
        return
    clearDirectoryLinkTarget(destination)
    createDirectoryLink(source, destination)


def readJsonObject(filePath: Path) -> dict:
    if not filePath.is_file():
        return {}
    rawText = filePath.read_text(encoding="utf-8").strip()
    return json.loads(rawText) if rawText else {}


def mergeAllowedPermissions(existingEntries: list[str]) -> list[str]:
    merged = list(existingEntries)
    for entry in DEFAULT_ALLOWED_PERMISSIONS:
        if entry not in merged:
            merged.append(entry)
    return merged


def updateCliSettings(settingsPath: Path) -> None:
    settingsPath.parent.mkdir(parents=True, exist_ok=True)
    settings = readJsonObject(settingsPath)
    settings["model"] = DEFAULT_PILOT_MODEL

    permissions = settings.setdefault("permissions", {})
    permissions["allow"] = mergeAllowedPermissions(list(permissions.get("allow") or []))

    settingsPath.write_text(json.dumps(settings, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    repositoryRoot = Path(__file__).resolve().parents[2]
    geminiHome = Path.home() / ".gemini"
    geminiConfig = geminiHome / "config"
    agySource = repositoryRoot / "agy"
    claudeInstructions = repositoryRoot / "claude" / "CLAUDE.md"

    linkFile(claudeInstructions, geminiHome / "AGENTS.md")
    linkDirectory(agySource / "rules", geminiConfig / "rules")
    linkDirectory(agySource / "agents", geminiConfig / "agents")
    linkFile(agySource / "hooks.json", geminiConfig / "hooks.json")
    updateCliSettings(geminiHome / "antigravity-cli" / "settings.json")

    print(
        f"Synced Antigravity config from {agySource} and {claudeInstructions} "
        f"(default pilot: {DEFAULT_PILOT_MODEL})"
    )


if __name__ == "__main__":
    main()
