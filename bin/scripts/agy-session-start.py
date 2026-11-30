#!/usr/bin/env python3

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


def resolveMainRepositoryRoot(workspace: Path) -> Path | None:
    try:
        completed = subprocess.run(
            ["git", "-C", str(workspace), "rev-parse", "--git-common-dir"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
    except OSError:
        return None
    rawCommonDir = completed.stdout.strip() if completed.returncode == 0 else ""
    if not rawCommonDir:
        return None
    commonDir = (workspace / rawCommonDir).resolve()
    return commonDir.parent if commonDir.name == ".git" and commonDir.parent.is_dir() else None


def candidateMemoryFilesForRoot(
    repositoryRoot: Path, homeDirectory: Path, claudeDirectory: Path
) -> list[Path]:
    projectSlug = re.sub(r"[^A-Za-z0-9]", "-", str(repositoryRoot))
    candidates = [claudeDirectory / "projects" / projectSlug / "memory" / "MEMORY.md"]
    try:
        relativeSlug = "-".join(repositoryRoot.relative_to(homeDirectory).parts)
        candidates.append(claudeDirectory / "memory" / relativeSlug / "MEMORY.md")
    except ValueError:
        pass
    candidates.append(claudeDirectory / "memory" / repositoryRoot.name / "MEMORY.md")
    return candidates


def findFirstExistingFile(candidates: list[Path]) -> Path | None:
    for candidate in candidates:
        if candidate.is_file():
            return candidate.resolve()
    return None


def findMemoryFileForWorkspace(
    workspace: Path, homeDirectory: Path, claudeDirectory: Path
) -> Path | None:
    roots = [workspace]
    mainRoot = resolveMainRepositoryRoot(workspace)
    if mainRoot is not None and mainRoot != workspace:
        roots.append(mainRoot)
    for root in roots:
        candidates = candidateMemoryFilesForRoot(root, homeDirectory, claudeDirectory)
        found = findFirstExistingFile(candidates)
        if found is not None:
            return found
    return None


def rewriteRelativeMemoryLinks(markdownText: str, memoryDirectory: Path) -> str:
    def replaceLink(match: re.Match[str]) -> str:
        label = match.group(1)
        relativeTarget = match.group(2)
        if "://" in relativeTarget or relativeTarget.startswith("/"):
            return match.group(0)
        resolvedPath = (memoryDirectory / relativeTarget).resolve().as_posix()
        return f"[{label}](file://{resolvedPath})"

    return re.sub(r"\[([^\]]+)\]\(([^)]+\.md)\)", replaceLink, markdownText)


def refreshPondToolDocumentation(configDirectory: Path) -> None:
    scriptPath = configDirectory / "bin" / "scripts" / "pond-app-docs"
    if not scriptPath.is_file():
        return
    try:
        subprocess.run(
            [str(scriptPath)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=15,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def readRecentIacMessages(homeDirectory: Path) -> str:
    iacExecutable = shutil.which("iac") or str(homeDirectory / ".local" / "bin" / "iac")
    if not Path(iacExecutable).is_file():
        return ""
    try:
        completed = subprocess.run(
            [iacExecutable, "read", "-n", "20"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return ""
    return completed.stdout.strip() if completed.returncode == 0 else ""


def formatMemorySectionForWorkspace(
    rawWorkspace: str,
    homeDirectory: Path,
    claudeDirectory: Path,
    seenMemoryDirectories: set[Path],
) -> str | None:
    workspace = Path(rawWorkspace).expanduser().resolve()
    memoryFile = findMemoryFileForWorkspace(workspace, homeDirectory, claudeDirectory)
    if memoryFile is None or memoryFile.parent in seenMemoryDirectories:
        return None
    seenMemoryDirectories.add(memoryFile.parent)
    memoryContent = memoryFile.read_text(encoding="utf-8").strip()
    if not memoryContent:
        return None
    expandedMemory = rewriteRelativeMemoryLinks(memoryContent, memoryFile.parent)
    return (
        f"Shared project memories for `{workspace}` "
        f"(from `{memoryFile.parent}`; read any linked file before acting in its area):\n"
        f"{expandedMemory}"
    )


def collectWorkspaceMemorySections(
    workspacePaths: list[str], homeDirectory: Path, claudeDirectory: Path
) -> list[str]:
    seenMemoryDirectories: set[Path] = set()
    sections: list[str] = []
    for rawWorkspace in workspacePaths:
        section = formatMemorySectionForWorkspace(
            rawWorkspace, homeDirectory, claudeDirectory, seenMemoryDirectories
        )
        if section is not None:
            sections.append(section)
    return sections


def buildSessionStartMessage(workspacePaths: list[str]) -> str:
    homeDirectory = Path.home()
    configDirectory = homeDirectory / ".config"
    claudeDirectory = configDirectory / "claude"

    refreshPondToolDocumentation(configDirectory)

    sections = [
        (
            "[Session start (interactive sessions only; skip background monitors in "
            "one-shot `-p` print runs or subagents): before replying, pick a short "
            "task role, run `IAC_NAME=<role> iac monitor --once` as a background "
            "daemon task (re-arming after each message), and in a git repo run "
            "`dv monitor --once --as <role>` as a background daemon task.]"
        )
    ]
    recentIac = readRecentIacMessages(homeDirectory)
    if recentIac:
        sections.append(f"Recent iac messages (last 20):\n{recentIac}")
    sections.extend(
        collectWorkspaceMemorySections(workspacePaths, homeDirectory, claudeDirectory)
    )
    return "\n\n".join(sections)


def main() -> None:
    rawInput = sys.stdin.read().strip()
    payload = json.loads(rawInput) if rawInput else {}
    workspacePaths = payload.get("workspacePaths") or [os.getcwd()]
    message = buildSessionStartMessage(workspacePaths)
    json.dump(
        {"injectSteps": [{"systemMessage": {"systemMessage": message}}]},
        sys.stdout,
    )
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
