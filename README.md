# Enterprise Bot — DevOps Technical Assignment

Local Kubernetes deployment and debugging exercise built with Docker, kind, `kubectl`, and Helm.

## Repository Layout

* `service/` — Application source code and `Dockerfile`
* `chart/` — Helm chart for deploying the service to the `demo` namespace
* `setup.sh` — One-command script to provision the `demo` kind cluster, install `ingress-nginx`, build/load the Docker image, and deploy the Helm release
* `lab/` — Part 4 debugging lab:
  * `broken-chart/` — Remediated Helm chart for `debug-lab`
  * `FINDINGS.md` — Root-cause analysis and diagnostic trail for all defects (including the `1024`-byte `io.LimitReader` truncation in `eb-debug-app:1.0.1`)
  * `part4-session.log` — Terminal session recording of the investigation
  * `cluster-state/` & `scenario.sh` — Unmodified lab environment files

## Quick Start

```bash
chmod +x setup.sh
./setup.sh
```

Verify the deployed service:

```bash
curl --resolve demo.local:80:127.0.0.1 [http://demo.local/](http://demo.local/)
curl --resolve demo.local:80:127.0.0.1 [http://demo.local/healthz](http://demo.local/healthz)
```

## AI Tool Disclosure

In accordance with the assignment guidelines, AI assistance (Gemini) was used as a debugging and review collaborator during this task:

* **Helm & Kubernetes Troubleshooting:** Assisted with reviewing Helm templates, validating `LimitRange` / `securityContext` / RBAC configurations, and structuring diagnostic `kubectl` checks.
* **Binary Analysis & Documentation:** Assisted with disassembling `eb-debug-app:1.0.1` (`objdump`) to verify the `0x400` (1,024-byte) `io.LimitReader` cap in `main.(*reporter).listPods` and organizing `lab/FINDINGS.md`.

All commands, cluster verifications, and code/chart modifications were executed, tested, and verified locally.
