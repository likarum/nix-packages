#!/usr/bin/env python3
"""Turn an agent's answer into a verdict this repository can act on.

The agent reads untrusted upstream data, so nothing it writes is trusted here:
its answer is parsed as JSON, checked against a fixed set of values, stripped of
anything that could forge the machine-readable marker or ping a person, and only
then rendered into a comment. The marker itself — the one scripts/automerge.sh
looks for — is written by this script, from the bytes of the pin, not by the
agent.

A verdict is bound to the pin content, not to a commit: Auto-merge replays the
same manifest on top of main, and that replay must not silently invalidate a
review, nor let a different pin inherit one.

Anything unexpected becomes a hold. Silence is never an approval.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

VERDICTS = ("approve", "hold")
CONFIDENCE = ("low", "medium", "high")
MAX_SUMMARY = 4000
MAX_FINDINGS = 20
MAX_FINDING = 500
MARKER = "<!-- agent-review package={package} pin={pin} verdict={verdict} -->"


def pin_digest(path):
    """Identify the pin by its bytes, so a replay on top of main keeps its review."""
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def extract_json(text):
    """The agent is asked for one JSON object; take it even if it added prose."""
    if not text or not text.strip():
        raise ValueError("empty answer")
    stripped = text.strip()
    fence = re.search(r"```(?:json)?\s*(\{.*?\})\s*```", stripped, re.S)
    candidate = fence.group(1) if fence else stripped
    if not candidate.startswith("{"):
        start, end = candidate.find("{"), candidate.rfind("}")
        if start < 0 or end < start:
            raise ValueError("no JSON object in the answer")
        candidate = candidate[start:end + 1]
    parsed = json.loads(candidate)
    if not isinstance(parsed, dict):
        raise ValueError("answer is not a JSON object")
    return parsed


def sanitize(text):
    """Keep the agent's prose readable, and unable to act.

    HTML comments would let it forge the marker Auto-merge trusts; "@" would let
    upstream text, quoted by the agent, ping people from this repository's
    account; control characters hide the rest of a line in a terminal.
    """
    text = str(text)
    text = text.replace("\r", "")
    text = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", text)
    text = text.replace("<!--", "&lt;!--").replace("-->", "--&gt;")
    text = re.sub(r"@([A-Za-z0-9])", "@\u200b" + r"\1", text)
    return text.strip()


def build_verdict(package, pin, answer):
    """Validate one agent answer. Anything off the fixed vocabulary is a hold."""
    verdict = answer.get("verdict")
    if verdict not in VERDICTS:
        raise ValueError(f"verdict must be one of {VERDICTS}, got {verdict!r}")
    confidence = answer.get("confidence")
    if confidence not in CONFIDENCE:
        raise ValueError(f"confidence must be one of {CONFIDENCE}, got {confidence!r}")
    findings = answer.get("findings") or []
    if not isinstance(findings, list):
        raise ValueError("findings must be a list")
    # A low-confidence approval is not an approval: it is exactly the case a
    # person should look at.
    if verdict == "approve" and confidence == "low":
        verdict = "hold"
        findings = ["Downgraded to hold: the agent approved with low confidence."] + findings
    return {
        "package": package,
        "pin": pin,
        "verdict": verdict,
        "confidence": confidence,
        "summary": sanitize(answer.get("summary", ""))[:MAX_SUMMARY],
        "findings": [sanitize(f)[:MAX_FINDING] for f in findings[:MAX_FINDINGS]],
    }


def held(package, pin, reason):
    return {"package": package, "pin": pin, "verdict": "hold", "confidence": "high",
            "summary": sanitize(reason)[:MAX_SUMMARY],
            "findings": ["No usable verdict was produced, so this pin is held."]}


def comment(verdict, report_bytes=None):
    """The pull request comment, marker included. The marker is ours, not the agent's."""
    head = ("### Revue agent : **approuvée**" if verdict["verdict"] == "approve"
            else "### Revue agent : **retenue**")
    lines = [MARKER.format(**verdict), "", head, "",
             f"Paquet `{verdict['package']}`, confiance `{verdict['confidence']}`, "
             f"empreinte du pin `{verdict['pin'][:16]}…`.", "",
             verdict["summary"] or "_(pas de résumé)_", ""]
    if verdict["findings"]:
        lines += ["**Points relevés**", ""] + [f"- {f}" for f in verdict["findings"]] + [""]
    if report_bytes is not None:
        lines += [f"Rapport d'artefact relu : {report_bytes} octets "
                  "(artefact de l'exécution Review).", ""]
    lines += ["---", "",
              "Cette revue porte sur le contenu de l'artefact et sur ce que l'amont en dit. "
              "Elle ne vaut pas une relecture humaine : un verdict « approuvée » ne prouve pas "
              "l'absence de porte dérobée dans du code natif, et ne dit rien du login, du "
              "trousseau ni du NPU. Pour bloquer la fusion malgré tout : label `hold`.",
              "", "_Verdict produit par un agent, posté par le workflow Review._"]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package")
    parser.add_argument("--pin", required=True, type=Path, help="the manifest under review")
    parser.add_argument("--answer", required=True, type=Path, help="the agent's raw output")
    parser.add_argument("--out", required=True, type=Path, help="validated verdict, as JSON")
    parser.add_argument("--comment-out", type=Path, help="rendered pull request comment")
    parser.add_argument("--report-bytes", type=int)
    args = parser.parse_args()

    pin = pin_digest(args.pin)
    try:
        raw = args.answer.read_text()
        # claude -p --output-format json wraps the answer; plain text works too.
        try:
            wrapper = json.loads(raw)
            text = wrapper["result"] if isinstance(wrapper, dict) and "result" in wrapper else raw
        except json.JSONDecodeError:
            text = raw
        verdict = build_verdict(args.package, pin, extract_json(text))
    except Exception as error:  # noqa: BLE001 - every failure is a hold, never a merge
        verdict = held(args.package, pin, f"The agent produced no usable verdict: {error}")
    args.out.write_text(json.dumps(verdict, indent=2, ensure_ascii=False) + "\n")
    if args.comment_out:
        args.comment_out.write_text(comment(verdict, args.report_bytes))
    print(f"{args.package}: {verdict['verdict']} ({verdict['confidence']}) for pin {pin[:16]}")


if __name__ == "__main__":
    main()
