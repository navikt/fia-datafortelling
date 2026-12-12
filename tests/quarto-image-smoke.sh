#!/bin/sh
set -eu

docker run --rm --pull=never --network none --platform linux/amd64 -i \
  --entrypoint python "${1:?Usage: sh tests/quarto-image-smoke.sh IMAGE}" - <<'PY'
import os
import re
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

assert (os.getuid(), os.getgid()) == (1069, 1069), "Expected the Nais runtime user"
for variable in ("XDG_CACHE_HOME", "XDG_DATA_HOME", "DENO_DIR"):
    with TemporaryDirectory(dir=os.environ[variable]):
        pass

with TemporaryDirectory(dir=Path.cwd()) as directory:
    workdir = Path(directory)
    (workdir / "smoke.qmd").write_text(
        """---
title: Quarto image smoke test
format: html
jupyter: python3
execute:
  echo: false
  daemon: false
---

```{python}
import os

import pandas as pd
import plotly.express as px

from datafortelling_utils.config import bigquery_kilde

os.environ["PROJECT"] = "smoke-project"
os.environ["DATASET"] = "smoke_dataset"
assert bigquery_kilde() == ("smoke-project", "smoke_dataset")
print("quarto-python-cell-executed")
data = pd.DataFrame({"x": [1, 2], "y": [3, 4]})
px.line(data, x="x", y="y")
```
""",
        encoding="utf-8",
    )
    subprocess.run(["quarto", "render", "smoke.qmd"], cwd=workdir, check=True)
    html = (workdir / "smoke.html").read_text(encoding="utf-8")
    assert "quarto-python-cell-executed" in html, "Missing Python cell output"
    assert re.search(r'<div\b[^>]*class="plotly-graph-div"', html), "Missing Plotly figure"
PY
