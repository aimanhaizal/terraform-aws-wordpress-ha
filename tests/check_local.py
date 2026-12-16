"""Run from the project root. No AWS provider, bootstrap or container execution."""
import base64
import gzip
import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


def check(ok, label):
    if not ok:
        raise SystemExit("FAIL " + label)
    print("PASS", label)


def run(*command, **kwargs):
    return subprocess.run(command, text=True, check=True, capture_output=True, **kwargs)


# Guard the current HCL test layout. Also review test changes manually.
files = set(Path().glob("*.tftest.*")) | set(Path("tests").rglob("*.tftest.*"))
check(files == {Path("tests/wp2.tftest.hcl"), Path("tests/wp3.tftest.hcl")},
      "reviewed test file inventory")
for path in sorted(files):
    text = path.read_text()
    runs = re.split(r'(?m)^run "[^"]+" \{', text)[1:]
    check(text.startswith('mock_provider "aws" {') and
          not re.search(r'(?m)^\s*(?:provider\s+"|providers\s*=|alias\s*=)', text) and
          runs and all(re.findall(r'(?m)^\s*command\s*=\s*(\w+)', block) == ["plan"]
                       for block in runs), f"{path}: mocked AWS, {len(runs)} explicit plans")

module = Path("modules/compute")
runtime = module / "runtime"
values = dict(filesystem="fs-01234567", access_point="fsap-01234567",
              db_secret="mock-db", auth_secret="mock-auth", region="ap-southeast-1",
              db_host="db.example.org", db_name="wordpress", domain="mock.cloudfront.net")
parts = {"entry": "entry.sh", "seed": "seed.sh", "ready": "ready.php",
         "common": "common.php", "config": "wp-config.php"}
for key, filename in parts.items():
    values[key] = (runtime / filename).read_text()

# A fresh empty directory avoids loading root configuration, state or providers.
with tempfile.TemporaryDirectory(dir="evidence") as temp:
    folder = Path(temp)
    template = (module / "bootstrap.sh.tftpl").resolve()
    encoded = base64.b64encode(json.dumps(values).encode()).decode()
    expression = f'base64gzip(templatefile({json.dumps(str(template))},jsondecode(base64decode("{encoded}"))))'
    result = run("terraform", "console", "-no-color", cwd=folder, input=expression + "\n")
    blob = base64.b64decode(json.loads(result.stdout))
    script = gzip.decompress(blob).decode()
    check(len(blob) <= 16384 and values["domain"] in script,
          f"Terraform templatefile with synthetic inputs, {len(blob)} gzip bytes")
    for name in ("bootstrap", "START", "ENTRY", "SEED"):
        body = script if name == "bootstrap" else script.split(
            f"<<'{name}'\n", 1)[1].split(f"\n{name}\n", 1)[0]
        run("bash", "-n", input=body)
        print("PASS bash -n", name)
    check("${pair#*=}" in script and "set -x" not in script and
          "origin_token" not in script and "master_user_secret" not in script and
          all(values[k] in script for k in ("db_secret", "auth_secret")),
          "runtime secret references, shell escaping and no tracing directives")
    check("tls,iam,accesspoint=fsap-01234567,noresvport" in script and
          script.count('findmnt -rn -M "$shared" -t nfs4') >= 2,
          "EFS mount options and repeated mount guards present")

    # Exercise only the file publisher on synthetic local directories.
    src, dest = folder / "bundle", folder / "target"
    for d in (src / "themes/demo", src / "plugins", dest / "themes/demo",
              dest / ".school-stage.interrupted"):
        d.mkdir(parents=True)
    (src / "themes/demo/style.css").write_text("demo")
    (src / "plugins/index.php").write_text("placeholder")
    (dest / "upload").write_text("keep")
    marker = dest / ".school-ready"
    cmd = ["bash", str(runtime / "seed.sh"), str(src), str(dest)]
    conflict = dest / "themes/demo/style.css"
    conflict.write_text("existing")
    failure = subprocess.run(cmd, capture_output=True)
    check(failure.returncode != 0 and not marker.exists() and conflict.read_text() == "existing",
          "seed conflict fails closed and preserves existing content")
    conflict.unlink()
    run(*cmd)
    check(marker.read_text() == "ready\n" and conflict.read_text() == "demo" and
          (dest / "upload").read_text() == "keep" and
          (dest / "plugins/index.php").read_text() == "placeholder",
          "local retry completes partial tree and preserves unrelated content")
    run(*cmd)
    check(marker.read_text() == "ready\n", "repeat local publication")

php = shutil.which("php") or shutil.which("php8.4")
if php:
    for path in sorted(runtime.glob("*.php")):
        print(run(php, "-n", "-l", str(path)).stdout.strip())
else:
    print("PENDING PHP lint: no php or php8.4 CLI on PATH")

for name in ("terraform.tfstate", "terraform.tfstate.backup", "review.tfplan",
             "private.tfvars", ".aws/credentials", "evidence/raw.txt", ".terraform/providers/mock"):
    run("git", "check-ignore", "-q", name)
print("PASS Git exclusion probes for state, plans, variables, credentials, raw evidence and providers")
