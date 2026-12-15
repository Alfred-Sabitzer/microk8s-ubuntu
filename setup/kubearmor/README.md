# MicroK8s KubeArmor

KubeArmor provides runtime security enforcement for Kubernetes workloads and hosts.
The MicroK8s addon uses Linux kernel security features such as eBPF and supported Linux
Security Modules (LSM) to block or audit process, file, and network activity.

## Prerequisites

- MicroK8s installed and running
- `sudo` and `microk8s` available in `PATH`
- A Linux host with compatible eBPF and LSM support
- The MicroK8s community addon repository (enabled automatically by the script)

## Enable KubeArmor

```bash
chmod +x kubearmor.sh
./kubearmor.sh
```

The script is idempotent. It:

1. Verifies that `sudo` and `microk8s` are available.
2. Waits until MicroK8s is ready.
3. Enables the `community` addon repository if needed.
4. Enables `kubearmor` if it is not already enabled.
5. Waits until MicroK8s reports ready again.

## Verify the installation

```bash
sudo microk8s status
sudo microk8s kubectl get pods --all-namespaces | grep -i kubearmor
sudo microk8s kubectl get crd | grep -i kubearmor
```

The KubeArmor policy resources include `KubeArmorPolicy` for workload pods and
`KubeArmorHostPolicy` for host nodes.

## Direct MicroK8s commands

```bash
sudo microk8s enable community
sudo microk8s enable kubearmor
sudo microk8s disable kubearmor
sudo microk8s kubectl get pods -n kubearmor
```

The exact namespace and pod names can differ by addon release. Use
`kubectl get pods --all-namespaces` if no `kubearmor` namespace is shown.

## Troubleshooting

Check addon status and cluster events:

```bash
sudo microk8s status
sudo microk8s kubectl get pods --all-namespaces
sudo microk8s kubectl get events --all-namespaces --sort-by=.lastTimestamp
```

For a failed pod, inspect its details and logs:

```bash
sudo microk8s kubectl get pod -n kubearmor
sudo microk8s kubectl describe pod -n kubearmor <pod-name>
sudo microk8s kubectl logs -n kubearmor <pod-name>
```

If the addon is unavailable, refresh MicroK8s addon status and ensure the community
repository is enabled:

```bash
sudo microk8s enable community
sudo microk8s status
```

## References

- [KubeArmor](https://kubearmor.io/)
- [MicroK8s addons](https://microk8s.io/docs/addons)
