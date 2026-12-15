"""Build a disposable NWN:EE heartbeat regression test from the bundled demo.

From the repository root use python -m tests.prepare_tick_native --help.
Run the result only in a private test directory with a stock NWN server.
Expect one deliberate TOO MANY INSTRUCTIONS in rw_tick, six heartbeats,
191 state events and RW_TICK_TEST FINISHED without RW_TICK_TEST FAIL.
No provider, Redis connection or running NWNX plugins are needed.
"""

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from roleweaver.module_export import pack
from roleweaver.module_reader.analysis_formats import Archive
from tools.module_copy import replace_resref, simple_fields

ROOT = Path(__file__).resolve().parents[1]


def between(source, start, end, replacement):
    left = source.index(start)
    right = source.index(end, left + len(start))
    return source[:left] + replacement + source[right:]


def instrument(scripts):
    """Count real bridge messages in module locals and simulate queue reads."""
    core = scripts / "rw_core.nss"
    source = between(
        core.read_text(encoding="utf-8"),
        "void RWEmit(json value)",
        "json RWBase(",
        """void RWEmit(json value)
{
    object m=GetModule();
    string name="test_"+RWS(value,"kind");
    SetLocalInt(m,name,GetLocalInt(m,name)+1);
}
""",
    )
    core.write_text(source, encoding="utf-8")
    tick = scripts / "rw_tick.nss"
    source = between(
        tick.read_text(encoding="utf-8"),
        'hello=JsonObjectSet(hello,"inventory_protocol"',
        "RWEmit(RWHealth(hello));",
        "",
    ).replace("RWEmit(RWHealth(hello));", "RWEmit(hello);")
    source = between(
        source,
        "int result = NWNX_Redis_LPOP",
        "if (resultType ==",
        """SetLocalInt(m,"test_reads",GetLocalInt(m,"test_reads")+1);
        int resultType=NWNX_REDIS_RESULT_NULL+(tick%2);
        string raw=(tick%2)?"{}":"";
        """,
    )
    # Interrupt only one actor after it has passed the normal binding guards.
    pos = source.index("if (GetIsDMPossessed(npc))", source.index("void RWActorStep"))
    source = (
        source[:pos]
        + ("if(tick==2 && slot==3){int count=0;while(count<1500000)count++;}\n    ")
        + source[pos:]
    )
    tick.write_text(
        source.replace(
            "RWImportNearby();",
            'RWImportNearby();SetLocalInt(GetModule(),"test_refresh",tick);',
        ),
        encoding="utf-8",
    )


def prepare(runtime, compiler, includes, output):
    if output.exists() or output.is_symlink() or output.name != "test.mod":
        raise ValueError("Choose a new test.mod in a disposable modules directory")
    demo = ROOT / "demo/world/YourWorld_Fixed.mod"
    ifo = Archive(demo).get("module", 2014)
    for field in simple_fields(ifo):
        if field.startswith("Mod_On"):
            script = "tickprobe" if field == "Mod_OnModLoad" else ""
            ifo, _ = replace_resref(ifo, field, script)
    changes = {("module", 2014): ifo}
    with tempfile.TemporaryDirectory() as folder:
        scripts = Path(folder) / "scripts"
        shutil.copytree(ROOT / "bridge", scripts)
        shutil.copyfile(
            ROOT / "tests/bridge_tick_native.nss", scripts / "tickprobe.nss"
        )
        instrument(scripts)
        paths = ";".join(str(p.resolve()) for p in [scripts, *includes])
        for name in ("tickprobe", "rw_tick"):
            subprocess.run(
                [
                    str(compiler),
                    "-n",
                    str(runtime),
                    "-i",
                    paths,
                    str(scripts / (name + ".nss")),
                ],
                check=True,
            )
            changes[name, 2010] = (scripts / (name + ".ncs")).read_bytes()
    pack(demo, output, changes)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime", type=Path, required=True)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--includes", type=Path, nargs="+", required=True)
    parser.add_argument("--output", type=Path, required=True)
    prepare(**vars(parser.parse_args()))
