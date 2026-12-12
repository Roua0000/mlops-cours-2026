import json, sys, pathlib
v = json.loads(pathlib.Path("poster_values.json").read_text())
s = pathlib.Path("poster.html.tpl").read_text()
for k, val in v.items():
    s = s.replace("{{" + k + "}}", val)
pathlib.Path("poster.html").write_text(s)
assert "{{" not in s, [l for l in s.splitlines() if "{{" in l]
