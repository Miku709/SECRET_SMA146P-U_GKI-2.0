#!/usr/bin/env python3
import json
import pathlib
import re
import sys


def main() -> None:
    if len(sys.argv) != 11:
        raise SystemExit(
            "Usage: inject_kleaf_manager.py <mgk.bzl> <manager-kernel-dir> "
            "<version> <git-version> <git-tag> <full-version> "
            "<signature-size> <signature-hash> <signature-release> <package>"
        )

    rules = pathlib.Path(sys.argv[1])
    source = pathlib.Path(sys.argv[2]).resolve()
    version, git_version, git_tag, full_version = sys.argv[3:7]
    signature_size, signature_hash, signature_release, package = sys.argv[7:11]
    text = rules.read_text()

    if not version.isdecimal():
        raise SystemExit("Manager kernel version must be numeric")
    if bool(git_version) != bool(git_tag):
        raise SystemExit("Manager Git version and tag must be supplied together")
    if git_version and not git_version.isdecimal():
        raise SystemExit("Manager Git version must be numeric")
    if bool(signature_size) != bool(signature_hash):
        raise SystemExit("Manager signature size and hash must be supplied together")
    if signature_size and not re.fullmatch(r"0x[0-9a-fA-F]+", signature_size):
        raise SystemExit("Manager signature size is invalid")
    if signature_hash and not re.fullmatch(r"[0-9a-f]{64}", signature_hash):
        raise SystemExit("Manager signature hash is invalid")
    if signature_release and (signature_release != "1" or not signature_hash):
        raise SystemExit("Manager release signature metadata is inconsistent")
    if package and not re.fullmatch(r"[A-Za-z0-9_.]+", package):
        raise SystemExit("Manager package name is invalid")

    branch_line = '    content.append("BRANCH=majesty")\n'
    implementation = text.find("def _mgk_build_config_impl(ctx):")
    if implementation < 0:
        raise SystemExit("KLEAF MGK build-config implementation was not found")
    if branch_line not in text:
        insertion = text.find("    if ctx.attr.gki_mixed_build:", implementation)
        if insertion < 0:
            raise SystemExit("KLEAF MGK build-config insertion point changed")
        text = text[:insertion] + branch_line + text[insertion:]

    arguments = [
        f"KSU_SRC={source}",
        f"KSU_VERSION={version}",
    ]
    if git_version:
        arguments.extend(
            (
                "KSU_GIT_VERSION_VALID=1",
                f"KSU_GIT_VERSION={git_version}",
                f"KSU_GIT_TAG={git_tag}",
            )
        )
    if full_version:
        arguments.extend(
            (
                f"KSU_VERSION_FULL={full_version}",
                f"KSU_VERSION_TAG={git_tag}",
            )
        )
    if signature_size:
        arguments.extend(
            (
                f"KSU_EXPECTED_SIZE2={signature_size}",
                f"KSU_EXPECTED_HASH2={signature_hash}",
            )
        )
    if signature_release:
        arguments.append(f"KSU_SECOND_SIGNATURE_RELEASE={signature_release}")
    if package:
        arguments.append(f"KSU_MANAGER_PACKAGE={package}")
    make_lines = "".join(
        f"                    {json.dumps(item)},\n" for item in arguments
    )

    markers = (
        'name = "{}_kernel_aarch64.{}".format(name, build),',
        'name = "{}.{}".format(name, build),',
    )
    for marker in markers:
        target = text.find(marker)
        if target < 0:
            raise SystemExit(f"KLEAF kernel target not found: {marker}")
        start = text.find("make_goals = [", target)
        end = text.find("\n                ],", start)
        if start < 0 or end < 0:
            raise SystemExit(f"KLEAF make_goals block not found after: {marker}")
        block = re.sub(
            r'^[ \t]*"KSU_[A-Z0-9_]+=.*",\n',
            "",
            text[start:end],
            flags=re.MULTILINE,
        )
        text = text[:start] + block + "\n" + make_lines.rstrip("\n") + text[end:]

    rules.write_text(text)


if __name__ == "__main__":
    main()
