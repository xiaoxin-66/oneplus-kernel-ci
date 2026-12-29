#!/usr/bin/env python3
"""Generate a repo local manifest that replaces unavailable CLO projects.

OnePlus device manifests can reference CLO branches that are not public yet
(for example OnePlus 16's ks-kernel.lnx.6.0.r2-rel).  This script keeps the
device manifest's own projects (the OnePlusOSS kernel repositories) and
replaces only the unavailable CLO projects with the matching AOSP projects
from the kernel manifest that the device's AOSP manifest points to.

The result is written as a local manifest; place it in
.repo/local_manifests/ and run `repo sync`.
"""

import argparse
import sys
import xml.etree.ElementTree as ET


def norm_path(path):
    path = (path or "").strip()
    while path.startswith("./"):
        path = path[2:]
    return path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--device-manifest", required=True)
    parser.add_argument("--kernel-manifest", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--aosp-fetch", default="https://android.googlesource.com")
    parser.add_argument("--aosp-remote", default="aosp")
    parser.add_argument(
        "--qcom-dtc-revision",
        default="kernel.build.lnx.3.0.r2-rel",
        help="public Qualcomm dtc branch used when the device manifest's 4.0 SHA is not public",
    )
    parser.add_argument(
        "--fork-owner",
        default="",
        help="override the OnePlusOSS origin projects with this GitHub account's forks",
    )
    args = parser.parse_args()

    device = ET.parse(args.device_manifest).getroot()
    kernel = ET.parse(args.kernel_manifest).getroot()

    kernel_by_path = {}
    for project in kernel.findall("project"):
        kernel_by_path[norm_path(project.get("path"))] = project

    default_node = kernel.find("default")
    default_revision = (
        default_node.get("revision") if default_node is not None else None
    ) or "main-kernel-2026"

    out = ET.Element("manifest")
    ET.SubElement(
        out,
        "remote",
        {"fetch": args.aosp_fetch, "name": args.aosp_remote},
    )
    if args.fork_owner:
        ET.SubElement(
            out,
            "remote",
            {"fetch": f"https://github.com/{args.fork_owner}", "name": "xiaoxin"},
        )

    replaced = 0
    forked = 0
    missing = []
    for project in device.findall("project"):
        if project.get("remote") == "origin" and args.fork_owner:
            ET.SubElement(out, "remove-project", {"name": project.get("name")})
            fork_project = ET.SubElement(
                out,
                "project",
                {
                    "remote": "xiaoxin",
                    "name": project.get("name"),
                    "path": project.get("path"),
                    "revision": project.get("revision") or "",
                },
            )
            for linkfile in project.findall("linkfile"):
                ET.SubElement(fork_project, "linkfile", dict(linkfile.attrib))
            forked += 1
            continue
        if project.get("remote") != "clo-la":
            continue

        path = norm_path(project.get("path"))
        relative = path
        if relative.startswith("kernel_platform/"):
            relative = relative[len("kernel_platform/") :]

        if relative == "external/qcom-dtc":
            # The OnePlus 16 manifest pins a qcom-dtc SHA from the 4.0 branch,
            # which is not public yet.  The public 3.0 branch already has the
            # files expected by soc-repo/BUILD.dtc (version_non_gen.h,
            # fdtoverlaymerge.c, ...), so keep using the Qualcomm fork instead
            # of the incompatible AOSP platform/external/dtc tree.
            ET.SubElement(
                out,
                "remove-project",
                {"name": project.get("name")},
            )
            new_project = ET.SubElement(
                out,
                "project",
                {
                    "remote": "clo-la",
                    "name": project.get("name"),
                    "path": project.get("path"),
                    "revision": args.qcom_dtc_revision,
                },
            )
            for linkfile in project.findall("linkfile"):
                ET.SubElement(new_project, "linkfile", dict(linkfile.attrib))
            replaced += 1
            continue

        source = kernel_by_path.get(relative)
        if source is None:
            missing.append((path, project.get("name")))
            continue

        ET.SubElement(
            out,
            "remove-project",
            {"name": project.get("name")},
        )
        new_project = ET.SubElement(
            out,
            "project",
            {
                "remote": args.aosp_remote,
                "name": source.get("name"),
                "path": project.get("path"),
                "revision": source.get("revision") or default_revision,
            },
        )
        for attr in ("groups", "clone-depth"):
            if source.get(attr):
                new_project.set(attr, source.get(attr))
        for linkfile in project.findall("linkfile"):
            ET.SubElement(new_project, "linkfile", dict(linkfile.attrib))
        replaced += 1

    if missing:
        print("Unmapped CLO projects:", file=sys.stderr)
        for path, name in missing:
            print(f"  {path} ({name})", file=sys.stderr)
        return 2

    ET.indent(out, space="  ")
    with open(args.output, "w", encoding="utf-8") as handle:
        handle.write('<?xml version="1.0" encoding="UTF-8"?>\n')
        handle.write(ET.tostring(out, encoding="unicode"))
        handle.write("\n")

    print(f"Replaced {replaced} CLO projects with AOSP projects -> {args.output}")
    if forked:
        print(f"Forked {forked} OnePlusOSS projects to {args.fork_owner} -> {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
