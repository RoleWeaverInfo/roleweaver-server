"""Compile a reviewed PW conversion using this server's matching bridge/includes."""

import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from roleweaver.module_export import compile_bundle


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--compiler", required=True, type=Path)
    parser.add_argument("--runtime", required=True, type=Path)
    parser.add_argument(
        "--includes",
        required=True,
        help="Matching server bridge and NWNX include paths, separated by semicolons",
    )
    args = parser.parse_args()
    compile_bundle(args.bundle, args.compiler, args.runtime, args.includes, print)
    print(
        "Created", args.bundle / "ai_world.mod", "with native quest scripts unchanged."
    )


if __name__ == "__main__":
    main()
