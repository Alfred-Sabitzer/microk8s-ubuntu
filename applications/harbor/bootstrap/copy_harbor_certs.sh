#!/usr/bin/env bash
############################################################################################
#
# copy certificates for harbor - two parts
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition
set -euo pipefail

cat << EOF
ansible@lxd:~$ cd Downloads/
ansible@lxd:~/Downloads$ sftp k8stest
Connected to k8stest.
sftp> ls
ansible                         ceph                            csi-s3                          find_unused_storage_buckets.sh  gitlab                          pki                             podman_webanalytics.env         
podman_webanalytics.sh          snap                            x.yaml                          
sftp> put harbor.test.slainte.at.tar.xz 
Uploading harbor.test.slainte.at.tar.xz to /home/ansible/harbor.test.slainte.at.tar.xz
harbor.test.slainte.at.tar.xz                                                                                                                                                                   100% 4204     1.5MB/s   00:00    
sftp> exit
ansible@lxd:~/Downloads$ ssh k8stest
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 6.8.0-155-generic x86_64)

 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

This system has been minimized by removing packages and content that are
not required on a system that users do not log into.

To restore this content, you can run the 'unminimize' command.
New release '26.04.1 LTS' available.
Run 'do-release-upgrade' to upgrade to it.

Last login: Fri Dec 25 11:45:23 2026 from 10.219.2.2
ansible@k8stest:~$ 


ansible@k8stest:~$ sudo mkdir -p /etc/containers/certs.d/harbor.test.slainte.at/                      
ansible@k8stest:~$ sudo tar -xf harbor.test.slainte.at.tar.xz -C /etc/containers/certs.d/
ansible@k8stest:~$ 

ansible@k8stest:~$ ls -lisa /etc/containers/certs.d/harbor.test.slainte.at/
total 20
32835 4 drwxr-xr-x 2 1001 1004 4096 Sep  1 09:40 .
32833 4 drwxr-xr-x 3 root root 4096 Dec 25 12:15 ..
32386 4 -rw-rw-r-- 1 1001 1004  562 Dec 15 17:16 ca.crt
 9194 4 -rw-rw-r-- 1 1001 1004 1407 Dec 15 17:16 client.cert
32331 4 -rw-rw-r-- 1 1001 1004 3243 Dec 15 17:16 client.key
ansible@k8stest:~$ 


EOF
