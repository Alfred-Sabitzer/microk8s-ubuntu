#!/bin/bash
############################################################################################
#
# build and deploy against Harbor Project webanalytics
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition
die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}
# Build
build="podman"
tag="$(date +'%Y%m%d')"
project="webanalytics"
image="webanalytics"
HARBOR_LINK="harbor.test.slainte.at"
export HARBOR_LINK build tag project image
# Build and push the image to Harbor
[[ -n "${HARBOR_USER:-}" && -n "${HARBOR_PASSWORD:-}" ]] || die "HARBOR_USER and HARBOR_PASSWORD are required"
printf '%s' "$HARBOR_PASSWORD" | "${build}" login "$HARBOR_LINK" -u "$HARBOR_USER" --password-stdin
# --network=host is needed becaus of lxd-container networking issues
image="webanalytics"
${build} build --network=host --no-cache --force-rm . -t "${HARBOR_LINK}/${project}/${image}:${tag}" -f dockerfile
digest=$(${build} push "${HARBOR_LINK}/${project}/${image}:${tag}" --digestfile=/dev/stdout | tail -n 1)
cat << EOF > ${build}_${project}.sh
#!/bin/bash
############################################################################################
#
# sign the image with cosign - This script only works on the node where Harbor is running, because it needs to access the Harbor service via the clusterIP.
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition
# Get service information from Harbor
export HARBOR_LINK=\$(sudo microk8s kubectl get services -n harbor harbor -o jsonpath='{.spec.clusterIP}')
build="${build}"
tag="${tag}"
project="${project}"
image="${image}"
digest="${digest}"
# sign the image with cosign
export COSIGN_USER=\$(sudo microk8s kubectl get secrets -n \${project} harbor-cosign -o jsonpath='{.data.username}' | base64 -d)
export HARBOR_PASSWORD=\$(sudo microk8s kubectl get secrets -n \${project} harbor-cosign -o jsonpath='{.data.password}' | base64 -d)
export COSIGN_PASSWORD=\$(sudo microk8s kubectl get secrets -n \${project} harbor-cosign -o jsonpath='{.data.cosign\.password}' | base64 -d)
export COSIGN_PRIVATE_KEY=\$(sudo microk8s kubectl get secrets -n \${project} harbor-cosign -o jsonpath='{.data.cosign\.key}' | base64 -d)
export COSIGN_PUBLIC_KEY=\$(sudo microk8s kubectl get secrets -n \${project} harbor-cosign -o jsonpath='{.data.cosign\.pub}' | base64 -d)
#
export DOCKER_CONFIG=\$(mktemp -d)
cosign login \${HARBOR_LINK} --username=\${COSIGN_USER} --password=\${HARBOR_PASSWORD}
#
cosign sign --key <(echo "\${COSIGN_PRIVATE_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
# Verifying with a public key variable
cosign verify --key <(echo "\${COSIGN_PUBLIC_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
echo "👍 ${project}/${image} Exit-Code: $?" >&2
#
EOF

cat << EOF > ${build}_${project}.env
############################################################################################
#
# image ${HARBOR_LINK}/${project}/${image}:${tag}
#
############################################################################################
export HARBOR_LINK="${HARBOR_LINK}"
export build="${build}"
export tag="${tag}"
export project="${project}"
export image="${image}"
export digest="${digest}"
EOF

image="geoipupdate"
${build} build --network=host --no-cache --force-rm . -t "${HARBOR_LINK}/${project}/${image}:${tag}" -f dockerfile_geoipupdate
digest=$(${build} push "${HARBOR_LINK}/${project}/${image}:${tag}" --digestfile=/dev/stdout | tail -n 1)

cat << EOF >> ${build}_${project}.sh
#
image="${image}"
digest="${digest}"
cosign sign --key <(echo "\${COSIGN_PRIVATE_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
# Verifying with a public key variable
cosign verify --key <(echo "\${COSIGN_PUBLIC_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
echo "👍 ${project}/${image} Exit-Code: $?" >&2
#
EOF

cat << EOF >> ${build}_${project}.env
############################################################################################
#
# image ${HARBOR_LINK}/${project}/${image}:${tag}
#
############################################################################################
export geoipupdate_HARBOR_LINK="${HARBOR_LINK}"
export geoipupdate_build="${build}"
export geoipupdate_tag="${tag}"
export geoipupdate_project="${project}"
export geoipupdate_image="${image}"
export geoipupdate_digest="${digest}"
EOF

image="postgres"
${build} build --network=host --no-cache --force-rm . -t "${HARBOR_LINK}/${project}/${image}:${tag}" -f dockerfile_postgres
digest=$(${build} push "${HARBOR_LINK}/${project}/${image}:${tag}" --digestfile=/dev/stdout | tail -n 1)

cat << EOF >> ${build}_${project}.sh
#
image="${image}"
digest="${digest}"
cosign sign --key <(echo "\${COSIGN_PRIVATE_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
# Verifying with a public key variable
cosign verify --key <(echo "\${COSIGN_PUBLIC_KEY}") --allow-insecure-registry  \${HARBOR_LINK}/\${project}/\${image}@\${digest}
echo "👍 ${project}/${image} Exit-Code: $?" >&2
#
EOF

cat << EOF >> ${build}_${project}.env
############################################################################################
#
# image ${HARBOR_LINK}/${project}/${image}:${tag}
#
############################################################################################
export postgres_HARBOR_LINK="${HARBOR_LINK}"
export postgres_build="${build}"
export postgres_tag="${tag}"
export postgres_project="${project}"
export postgres_image="${image}"
export postgres_digest="${digest}"
EOF


cat << EOF >> ${build}_${project}.sh
#
rm -rf "\${DOCKER_CONFIG}"
unset COSIGN_USER
unset HARBOR_PASSWORD
unset COSIGN_PASSWORD
unset COSIGN_PRIVATE_KEY
unset COSIGN_PUBLIC_KEY
#
EOF
chmod 755 ${build}_${project}.sh
#