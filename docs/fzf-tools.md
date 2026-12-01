# kube, logs and ports

These three tools are full-screen terminal interfaces built on
[fzf](https://github.com/junegunn/fzf). They are in one file because they share
keys, settings and system notes. The [README](../README.md) has the requirements
and the installation. [development.md](development.md) explains how the tools
work.

- [What they share](#what-they-share)
- [kube](#kube)
- [logs](#logs)
- [ports](#ports)
- [Environment variables](#environment-variables)
- [System notes](#system-notes)

## What they share

- Views, sorting, filters and refresh update the list in place, in the same
  `fzf`. Some actions and pickers open another screen.
- The header shows the keys. In `kube`, it shows the main keys of the current
  view. For example, `nodes` shows `cordon/drain`, and `pods` hides `restart`
  and `scale`. Type to filter the list. Press `?` in the main list for the keys.
- The list refreshes by itself. In `kube`, the automatic refresh keeps the data
  of the `overview` and `ips` views for 20 seconds and of the `config` view for
  45 seconds. The other views read the cluster at each refresh. `F5` always
  reads it. `kube` and `logs` also cache the preview.
- The `kube` changes and the `ports` kills print the real command, such as
  `$ kubectl rollout restart …` or `$ kill -TERM …`. They also ask for
  confirmation first. `exec` and port-forward print the command, but do not ask.
- `kube` and `logs` use your **current** `kubectl` context. They read from the
  cluster. Their view state is in a temporary folder that they remove on exit.

## kube

`kube` shows a Kubernetes cluster in seven views:

| View | What it shows |
|------|---------------|
| `overview` | The problems on top, then the Deployments, StatefulSets and DaemonSets with the image, CPU and memory |
| `pods` | Pods with the IP, image, CPU, memory and node |
| `nodes` | Nodes with the status, type, CPU, memory and number of pods |
| `events` | The Warning events, newest first |
| `ingress` | Ingresses with the hosts and TLS |
| `config` | Secrets and ConfigMaps |
| `ips` | The IPs of pods, Services, nodes and ingresses |

CPU and memory need `metrics-server`. The type of a node (`spot` or
`on-demand`) comes from the GKE labels only. A node without them shows as
`on-demand`.

### Keys of kube

```text
Tab / Shift-Tab  switch view        ^N  namespace scope    ^T  cycle sort
Enter            primary action     ^D  describe+events     ^Y  view YAML
^R restart  ^S scale  ^X delete  ^P pods    ^A  actions menu
^L  toggle auto-refresh   F5  reload now    ?  help          Esc quit
```

`^T` cycles the name, CPU, memory and restarts. CPU and memory change the order
of `overview` and `pods`, and restarts only that of `pods`. An action that does
not apply to the row says so. `^X` deletes a pod, a Job, an ingress, a Secret or
a ConfigMap. Jobs show only as problems in `overview`.

### Actions menu

`^A` opens the actions that apply to the row. Besides the keys above, it has:

- **Workloads:** rollback, watch the rollout and set the image. A Deployment or
  a StatefulSet also has scale to zero and port-forward.
- **Pods:** logs of the previous container, exec (shell), port-forward, and
  `kubectl cp` to copy a file out of the pod.
- **Services:** port-forward.
- **Nodes:** cordon, uncordon and drain.
- **Secrets:** reveal, which shows the decoded values.

Changes ask for confirmation first. For **drain** and **reveal**, you must type
the name of the node or the Secret. **Drain runs
`kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`, so the data
in the `emptyDir` volumes of the evicted pods is lost.**

`^Y` in the menu copies the command to the clipboard. A value that the action
asks for later, such as the number of replicas, is a placeholder like `<N>`.

### IP view

The `ips` view (the last tab) lists pod IPs, Service ClusterIPs and external
IPs, node addresses and ingress external IPs. IPv4 addresses sort by number, so
part of an address narrows the list to a subnet. The namespace scope does not
hide nodes. `Enter` depends on the row: logs for a pod, port-forward for a
Service, the pods of a node, or the URL of an ingress.

## logs

`logs` follows the logs of Deployments, StatefulSets, DaemonSets and standalone
Jobs, in all namespaces.

| Command | What it does |
|---------|--------------|
| `logs` | Opens the picker |
| `logs <query>` | Follows the only match, or opens the picker with the filter when there are several |
| `logs <ip>` | Finds the owner of an IPv4 address and acts on it |
| `logs -n <N> [query]` | Sets the number of first history lines (default 100) |
| `logs -p [query]` | Shows the logs of the **previous** container of a pod, for example after a crash, and does not follow them |

Each pod and container gets one of five colors, and the colors repeat. When the
stream ends, for example after a restart, `logs` connects again. `Ctrl-C` stops
it. For a workload, `logs` asks `kubectl` for at most 20 log streams at the same
time (`--max-log-requests=20`).

### Keys of logs

`Enter` follow · `^P` pod view · `^F` follow by IP · `^N` namespace scope ·
`^T` sort (name / ns / unready first) · `?` help · `Esc` quit

### Jobs

Jobs show a state instead of ready/desired: `running`, `retry N` (it runs again
after N failed attempts), `done`, `failed` or `pending`. When a Job finishes,
`logs` stops following it. When its pods are already gone
(`ttlSecondsAfterFinished`), it says so. Jobs that a CronJob created are not in
the list.

### Find an IP

`^P` already filters by **pod** IP. The pod view is
`kubectl get pods -A -o wide`, which has an IP column. `^F` and `logs <ip>` also
find **Service, node and Ingress** addresses. They accept only a full IPv4
address. The order is **node > pod > Service > Ingress**:

- **Node:** it opens the pod view with the node name as the filter. A
  `hostNetwork` pod only borrows the address of its node, so the answer is the
  node. A note lists the other owners of the address, or counts them by type
  when there are more than three.
- **Pod:** it follows the pod.
- **Service:** it opens the pods behind it. A LoadBalancer address is normally
  on the Service in front of the ingress controller *and* on every Ingress
  behind it. So it resolves to that Service.
- **Ingress:** an address that no Service shares is only identified.

`-p` works with an IP address only when it resolves to a pod.

## ports

`ports` shows the processes that listen on TCP ports, and it can stop them.

| Command | What it does |
|---------|--------------|
| `ports` | Opens the picker |
| `ports <query>` | Lists the matches of a port, a PID or part of a process name |
| `ports kill [<query>]` | Stops **all** the matches, after a confirmation. With no query, it opens the picker |

`ports` sends `SIGTERM`. If the process still runs after about 2 seconds, it
sends `SIGKILL`. It asks for confirmation first, and again for a process of
another user. The picker marks other users in yellow. Each process name gets one
of five colors, and the colors repeat.

### Keys of ports

`Enter` kill · `Tab` multi-select · `^T` sort (port / process / pid / user) ·
`^O` toggle own/all processes · `?` help · `Esc` cancel

`ports` is one self-contained file. You can copy only that file to a machine
that has `zsh`, `lsof` and `fzf`. `kube` and `logs` need `lib/` next to them.

## Environment variables

| Variable | Default | Effect |
|----------|---------|--------|
| `KUBE_REFRESH` | `5` | Seconds between the automatic refreshes of `kube`. `0` starts paused |
| `KUBE_PREVIEW_TTL` | `20` | Seconds that `kube` keeps a preview |
| `LOGS_REFRESH` / `PORTS_REFRESH` | `5` / `4` | Seconds between the automatic refreshes of the list. `0` disables them |
| `LOGS_PREVIEW_TTL` | `20` | Seconds that `logs` keeps a preview |
| `KUBE_ALL` | not set | `1` also shows the cert-manager ACME solver ingresses, in `ingress` and `ips` |

## System notes

- The three tools support macOS, Linux and WSL2. `lib/kubetui.zsh` finds the
  commands that differ between systems when it runs: the file time (`mtime`),
  the clipboard (`clip`), the URL opener (`url_opener`) and the check for a busy
  port (`port_busy`). `ports` has its own copy of what it needs.
- **Copy** uses `pbcopy`, `wl-copy`, `xclip`, `xsel` or `clip.exe` (WSL2), the
  first one that it finds. With none of them, it copies nothing and shows a
  message.
- **Open URL** uses `open` on macOS, or `xdg-open`, `wslview` or `explorer.exe`
  on other systems. With none of them, `kube` copies the URL instead.
- **Inside WSL2, `ports` sees only the WSL network namespace.** `lsof` does not
  see a port that a Windows process holds. Find it on the Windows side with
  `Get-NetTCPConnection -State Listen`.
