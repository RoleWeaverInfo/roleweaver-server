"""Build a disposable, offline NPC item-use fixture for a world's own potions.

Compile tests/item_native.nss as invtest.ncs and the current rw_item_ai.nss
with the world's bridge settings. Pass their directory, a module containing
the two potion blueprints, their resrefs and a new path ending in test.mod.
Run test.mod in an isolated NWN:EE server and check RW_ITEM_TEST log lines.
No connection to Redis, NWNX or a live world is needed.
"""

import argparse
from pathlib import Path

from roleweaver.module_export import pack
from roleweaver.module_reader.analysis_formats import Archive
from roleweaver.module_reader.gff_writer import read, write
from tools.module_copy import replace_resref, simple_fields


def prepare(compiled, source, cure, haste, output):
    demo = Path(__file__).resolve().parents[1] / "demo/world/YourWorld_Fixed.mod"
    ifo = Archive(demo).get("module", 2014)
    for field in simple_fields(ifo):
        if field.startswith("Mod_On"):
            ifo, _ = replace_resref(
                ifo, field, "invtest" if field == "Mod_OnModLoad" else ""
            )
    changes = {("module", 2014): ifo}
    for name in ("rw_item_ai", "invtest"):
        changes[name, 2010] = (compiled / (name + ".ncs")).read_bytes()
    world = Archive(source)
    changes["test_cure", 2025] = world.get(cure, 2025)
    changes["test_haste", 2025] = world.get(haste, 2025)
    # Exercise a carried item costing two charges per use independently of
    # the single-use potion. Only the private test copy is modified.
    signature, root = read(changes["test_cure", 2025])
    fields = root[1]
    fields.update(
        BaseItem=(5, 24),
        Tag=(10, b"TestCharm"),
        TemplateResRef=(11, b"test_charm"),
        Charges=(0, 8),
    )
    fields["PropertiesList"][1][0][1]["CostValue"] = (2, 5)
    changes["test_charm", 2025] = write(signature, root)
    pack(demo, output, changes)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("compiled", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("cure")
    parser.add_argument("haste")
    parser.add_argument("output", type=Path)
    prepare(**vars(parser.parse_args()))
