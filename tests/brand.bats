#!/usr/bin/env bats
load test_helper

@test "paper owl uses a scalable, self-contained subset of SVG" {
  python3 - "$OH_REPO_ROOT/share/omarchohard/icons/omarchohard.svg" <<'PY'
import re
import sys
from pathlib import Path
from xml.etree import ElementTree

source = Path(sys.argv[1]).read_text()
assert "<!" not in source and "<?" not in source
root = ElementTree.fromstring(source)
ns = "{http://www.w3.org/2000/svg}"
assert root.tag == ns + "svg"
assert root.attrib == {"viewBox": "0 0 96 96", "role": "img", "aria-label": "Omarchohard"}
allowed = {"path": {"d", "fill"}, "circle": {"cx", "cy", "r"}, "g": {"fill"}}
for element in list(root.iter())[1:]:
    assert element.tag.startswith(ns)
    assert set(element.attrib) == allowed[element.tag[len(ns):]]
    if "fill" in element.attrib:
        assert re.fullmatch(r"#[0-9A-F]{6}", element.attrib["fill"])
assert len(root.findall(".//" + ns + "circle")) == 2
assert len(root.findall(ns + "path")) >= 5
PY
}
