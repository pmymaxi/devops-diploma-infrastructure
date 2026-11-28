#!/usr/bin/env python3
"""Idempotently add the S3 endpoint setting consumed by foundation/terraform.sh."""
from __future__ import annotations

import json
import os
import re
import shutil
from datetime import datetime
from pathlib import Path

root = Path(__file__).resolve().parent
vars_path = root / "variables.tf"
tfvars_path = root / "foundation.auto.tfvars.json"
endpoint = "https://storage.yandexcloud.net"

for path in (vars_path, tfvars_path):
    if not path.is_file():
        raise SystemExit(f"Required file not found: {path}")

with tfvars_path.open(encoding="utf-8") as stream:
    data = json.load(stream)
if not isinstance(data, dict):
    raise SystemExit("foundation.auto.tfvars.json must contain a JSON object")
if "default_zone" not in data:
    raise SystemExit("default_zone is missing from foundation.auto.tfvars.json")

current_endpoint = data.get("object_storage_endpoint")
if current_endpoint is not None and current_endpoint != endpoint:
    raise SystemExit(
        "object_storage_endpoint already exists with a different value; "
        "review it manually and do not overwrite it."
    )

text = vars_path.read_text(encoding="utf-8")
variable_name = 'variable "object_storage_endpoint"'
if variable_name not in text:
    block = '''\n\nvariable "object_storage_endpoint" {
  description = "HTTPS endpoint Object Storage, используемый terraform.sh для S3 backend."
  type        = string

  validation {
    condition     = can(regex("^https://[A-Za-z0-9.-]+(:[0-9]+)?$", var.object_storage_endpoint))
    error_message = "object_storage_endpoint должен быть корректным HTTPS endpoint."
  }
}
'''
    backup = vars_path.with_name(
        vars_path.name + ".before-backend-endpoint-" + datetime.now().strftime("%Y%m%d-%H%M%S")
    )
    shutil.copy2(vars_path, backup)
    vars_path.write_text(text.rstrip() + block, encoding="utf-8")
    print(f"Updated variables.tf (backup: {backup.name})")
else:
    print("variables.tf already declares object_storage_endpoint")

if current_endpoint is None:
    backup = tfvars_path.with_name(
        tfvars_path.name + ".before-backend-endpoint-" + datetime.now().strftime("%Y%m%d-%H%M%S")
    )
    shutil.copy2(tfvars_path, backup)
    data["object_storage_endpoint"] = endpoint
    mode = tfvars_path.stat().st_mode & 0o777
    tmp_path = tfvars_path.with_suffix(tfvars_path.suffix + ".tmp")
    with tmp_path.open("w", encoding="utf-8") as stream:
        json.dump(data, stream, ensure_ascii=False, indent=2)
        stream.write("\n")
    os.chmod(tmp_path, mode)
    os.replace(tmp_path, tfvars_path)
    print(f"Updated foundation.auto.tfvars.json (backup: {backup.name})")
else:
    print("foundation.auto.tfvars.json already has the expected endpoint")

print("Foundation backend configuration is ready.")
