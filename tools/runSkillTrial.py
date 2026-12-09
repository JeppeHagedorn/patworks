#!/usr/bin/env python3
"""Small-model trial of the usage skill (skills/patworks-matlab).

For each task in tests/fixtures/skillTrials/tasks.json a fresh headless agent
on a small model gets a scratch folder that holds only a copy of the skill,
and writes one MATLAB script from it. The script is stored as
tests/fixtures/skillTrials/<id>.txt (text, so a syntax error cannot stop the
code-analysis gate) and tests/SkillTrialScriptsTest.m runs it in CI.

A summary (which skill files the agent read, their size, anything read
outside the skill) goes to tests/fixtures/skillTrials/trial.json.

    python3 tools/runSkillTrial.py                 # all tasks
    python3 tools/runSkillTrial.py calibrate screen
    python3 tools/runSkillTrial.py --model haiku --workdir /tmp/trial

Needs the `claude` command line. Fix the skill text, not the generated
script, when a script fails.
"""
import argparse
import concurrent.futures
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "skills" / "patworks-matlab"
FIXTURES = ROOT / "tests" / "fixtures" / "skillTrials"


def run_task(task, preamble, model, workdir):
    folder = Path(workdir) / task["id"]
    if folder.exists():
        shutil.rmtree(folder)
    folder.mkdir(parents=True)
    shutil.copytree(SKILL, folder / "skill")
    prompt = preamble + "\n\nTask: " + task["prompt"]
    # Restricted mode confines the file tools to the scratch folder and
    # ignores user and project settings; no shell, no web, no MCP servers.
    command = ["claude", "-p", prompt, "--model", model, "--restricted", "--strict-mcp-config",
               "--tools", "Read,Glob,Grep,Write", "--allowedTools", "Read,Glob,Grep,Write",
               "--output-format", "stream-json", "--verbose"]
    done = subprocess.run(command, cwd=folder, capture_output=True, text=True, timeout=1200)
    (folder / "transcript.jsonl").write_text(done.stdout)

    read, outside, served = [], [], ""
    for line in done.stdout.splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        message = event.get("message") or {}
        if event.get("type") == "assistant":
            served = message.get("model", served)
            for part in message.get("content", []):
                if part.get("type") != "tool_use":
                    continue
                target = part.get("input", {}).get("file_path") or part.get("input", {}).get("path") or ""
                if part.get("name") == "Read" and target:
                    path = Path(target) if Path(target).is_absolute() else folder / target
                    try:
                        read.append(str(path.resolve().relative_to((folder / "skill").resolve())))
                    except ValueError:
                        if folder.resolve() not in path.resolve().parents:
                            outside.append(target)
    script = folder / "script.m"
    result = {"id": task["id"], "model": served or model, "wroteScript": script.is_file(),
              "filesRead": sorted(set(read)), "readOutsideSkill": sorted(set(outside)),
              "skillCharactersRead": sum(len((SKILL / name).read_text()) for name in set(read)
                                         if (SKILL / name).is_file())}
    if script.is_file():
        text = script.read_text()
        (FIXTURES / (task["id"] + ".txt")).write_text(text)
        result["scriptLines"] = text.count("\n") + 1
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("tasks", nargs="*", help="task ids (default: all)")
    parser.add_argument("--model", default="haiku")
    parser.add_argument("--workdir", default=None, help="scratch folder (default: a temporary one)")
    parser.add_argument("--jobs", type=int, default=4)
    arguments = parser.parse_args()

    plan = json.loads((FIXTURES / "tasks.json").read_text())
    tasks = [t for t in plan["tasks"] if not arguments.tasks or t["id"] in arguments.tasks]
    workdir = arguments.workdir or tempfile.mkdtemp(prefix="patworks-skill-trial-")
    with concurrent.futures.ThreadPoolExecutor(arguments.jobs) as pool:
        results = list(pool.map(lambda t: run_task(t, plan["preamble"], arguments.model, workdir), tasks))

    summary_file = FIXTURES / "trial.json"
    summary = json.loads(summary_file.read_text()) if summary_file.is_file() else {"results": {}}
    for result in results:
        summary["results"][result["id"]] = result
        print("%-22s read %-60s %5d chars%s" % (result["id"], ",".join(
            Path(n).stem for n in result["filesRead"]), result["skillCharactersRead"],
            "" if result["wroteScript"] else "  NO SCRIPT"))
        if result["readOutsideSkill"]:
            print("    read outside the skill:", result["readOutsideSkill"])
    summary_file.write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n")
    print("Transcripts:", workdir)


if __name__ == "__main__":
    main()
