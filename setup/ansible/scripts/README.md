# Ansible setup scripts

This directory contains Ansible playbooks and shell helpers for configuring the
cluster hosts. It includes host discovery, networking, NTP, locale, hostname,
 storage, certificate, kubeconfig, and Ceph setup tasks.

Run the scripts from the parent `ansible` directory so relative inventory and
configuration paths resolve correctly. Review host variables and credentials
before running a playbook against production machines.
