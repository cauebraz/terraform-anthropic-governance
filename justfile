set shell := ["bash", "-euo", "pipefail", "-c"]

modules := "modules/requirements modules/workspace modules/agent-environment"
examples := "examples/basic examples/enterprise examples/agent-sandbox"
lock_platforms := "-platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64"

default:
    @just --list

fmt:
    terraform fmt -recursive

fmt-check:
    terraform fmt -recursive -check -diff

init:
    for d in . {{modules}} {{examples}}; do terraform -chdir="$d" init -backend=false -input=false -no-color >/dev/null; done

validate: init
    for d in . {{modules}} {{examples}}; do echo "validate $d"; terraform -chdir="$d" validate -no-color; done

lint:
    tflint --init --config "$PWD/.tflint.hcl"
    tflint --recursive --config "$PWD/.tflint.hcl"

test: init
    for d in . {{modules}}; do echo "test $d"; terraform -chdir="$d" test -no-color; done

security:
    trivy config --exit-code 1 --severity HIGH,CRITICAL --skip-dirs '**/.terraform' .
    checkov --directory . --framework terraform --quiet --compact --skip-path '\.terraform'

docs:
    for d in . {{modules}}; do terraform-docs markdown table --config .terraform-docs.yml "$d"; done

docs-check:
    for d in . {{modules}}; do terraform-docs markdown table --config .terraform-docs.yml --output-check "$d"; done

lock:
    for d in {{examples}}; do terraform -chdir="$d" providers lock {{lock_platforms}}; done

check: fmt-check validate lint test security docs-check

check-ci: check
