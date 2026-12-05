# Findings — Part 4 debug lab

---

## Defect 1 — Migration Job `restartPolicy: Always`

**Symptom:**
`helm upgrade --install debug-lab ./broken-chart -n debug-lab` failed admission on `Job/migrate`:
`Job.batch "migrate" is invalid: spec.template.spec.restartPolicy: Unsupported value: "Always": supported values: "OnFailure", "Never"`

**Cause:**
`broken-chart/templates/migrate-job.yaml` set `spec.template.spec.restartPolicy: Always`, which is invalid for Kubernetes `batch/v1` `Job` pods.

**Fix:**
Changed `restartPolicy` in `broken-chart/templates/migrate-job.yaml` from `Always` to `Never` so the migration container runs once and exits cleanly.

**How I found it:**
Ran `./scenario.sh up` and inspected the Helm/Kubernetes API validation error on `Job/migrate`.

---

## Defect 2 — Missing Numeric `runAsUser` with `runAsNonRoot: true`

**Symptom:**
Pods across the release failed to start with `CreateContainerConfigError`:
`Error: container has runAsNonRoot and image will run as root`

**Cause:**
All workload templates (`backend.yaml`, `gateway.yaml`, `metrics.yaml`, `migrate-job.yaml`, `reporter.yaml`, `worker.yaml`) enforced `securityContext.runAsNonRoot: true` without specifying a numeric `runAsUser`, while `docker.io/ebinterview/eb-debug-app:1.0.1` defaults to UID `0`.

**Fix:**
Added `runAsUser: 65532` alongside `runAsNonRoot: true` in the container `securityContext` of all six workload templates.

**How I found it:**
Checked `kubectl get pods -n debug-lab` and `kubectl describe pod` events showing `CreateContainerConfigError`.

---

## Defect 3 — `metrics` CPU Limits Exceed Namespace `LimitRange`

**Symptom:**
The `metrics` Deployment stayed at `0/1` ready pods; its ReplicaSet failed pod creation with:
`Error creating: pods "metrics-..." is forbidden: maximum cpu usage per Container is 1, but limit is 4`

**Cause:**
`broken-chart/values.yaml` configured `metrics.resources` with `requests.cpu: "2"` and `limits.cpu: "4"`, violating `LimitRange/debug-lab-guardrails` (`max.cpu: "1"`).

**Fix:**
Updated `metrics.resources` in `broken-chart/values.yaml` to `requests.cpu: "50m"` and `limits.cpu: "200m"` to stay within the namespace `LimitRange`.

**How I found it:**
Inspected `kubectl describe rs` / `kubectl get events -n debug-lab` after `metrics` had zero pods scheduled.

---

## Defect 4 — `gateway` `BACKEND_URL` Cross-Namespace DNS Mismatch & Service Port Alignment

**Symptom:**
`gateway` readiness probes and `/status` checks failed because `gateway` could not reach `backend`.

**Cause:**
`broken-chart/values.yaml` set `gateway.env.BACKEND_URL` to `http://backend.default.svc:8080` instead of `http://backend.debug-lab.svc:8080`, and workloads required `PORT: "8080"` to align with `common.port: 8080`.

**Fix:**
Updated `gateway.env.BACKEND_URL` to `http://backend.debug-lab.svc:8080` and added `PORT: "8080"` to workload `env` blocks in `broken-chart/values.yaml`. Verified via `kubectl get --raw "/api/v1/namespaces/debug-lab/services/http:gateway:80/proxy/status"`, which returned `{"app":"gateway","backend":"ok","backend_url":"http://backend.debug-lab.svc:8080",...,"self":"ok","version":"2.0.0"}`.

**How I found it:**
Inspected `broken-chart/values.yaml` and queried `/healthz` and `/status` via the Kubernetes service proxy.

---

## Defect 5 — `worker` Read-Only Root Filesystem Blocking `/var/cache/app`

**Symptom:**
The `worker` pod entered `CrashLoopBackOff` on startup with:
`FATAL: worker could not initialise its cache: mkdir /var/cache/app: read-only file system`

**Cause:**
`broken-chart/templates/worker.yaml` enforces `securityContext.readOnlyRootFilesystem: true`, blocking writes to `/var/cache/app`.

**Fix:**
Added an `emptyDir` volume (`cache`) mounted at `/var/cache/app` in `broken-chart/templates/worker.yaml` while preserving `readOnlyRootFilesystem: true`.

**How I found it:**
Checked `kubectl logs -n debug-lab -l app=worker` during `CrashLoopBackOff`.

---

## Defect 6 — `RoleBinding` Bound to `default` ServiceAccount Instead of `reporter` (Plus Application Binary 1 KiB Truncation in `eb-debug-app:1.0.1`)

**Symptom:**
1. Initially, `kubectl auth can-i list pods -n debug-lab --as=system:serviceaccount:debug-lab:reporter` failed due to missing RBAC binding.
2. After fixing RBAC, `reporter` still returned `503 Service Unavailable` on `/healthz` and `/report` (`parse pod list: unexpected end of JSON input`).

**Cause:**
1. **Chart defect (`broken-chart/templates/rbac.yaml`):** `RoleBinding/reporter-read` bound `Role/reporter-read` to `ServiceAccount` `default` instead of `reporter` (`{{ .Values.reporter.serviceAccountName }}`).
2. **Application binary defect (`eb-debug-app:1.0.1`):** Disassembling `main.(*reporter).listPods` (`0x6a36c0`) in `eb-debug-app` revealed `0x6a3b5c: movq $0x400, 0x10(%rax)`, wrapping `GET /api/v1/namespaces/debug-lab/pods?limit=100` in `io.LimitReader(resp.Body, 1024)`. Because the namespace `PodList` JSON (~15-20 KB including `managedFields`) exceeds 1,024 bytes, the stream truncates mid-JSON and `json.Unmarshal` fails with `unexpected end of JSON input`.

**Fix:**
1. Updated `broken-chart/templates/rbac.yaml` `subjects[0].name` from `default` to `{{ .Values.reporter.serviceAccountName }}` (`reporter`), verified via `./scenario.sh verify` (`PASS ServiceAccount debug-lab/reporter can list pods`) and a direct `curl` with the `reporter` token returning `HTTP/2 200` with the full `PodList`.
2. Per lab rules (`image.repository` and `image.tag` must not be changed), kept the image tag untouched and documented the required binary fix in `eb-debug-app`: increase or remove the `1024`-byte `io.LimitReader` cap in `main.(*reporter).listPods` (and/or request `Accept: application/json;as=PartialObjectMetadataList`).

**How I found it:**
Inspected `broken-chart/templates/rbac.yaml`, verified API access using `kubectl create token reporter -n debug-lab` + `curl`, extracted `eb-debug-app` from `demo-control-plane`, and disassembled `main.(*reporter).listPods` with `objdump` to locate the `0x400` byte read limit.
