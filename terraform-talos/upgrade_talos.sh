#! /bin/bash

set -e

control_node=$(echo "var.cluster_vip" | tofu console | jq -r)
talos_version=$(echo "var.talos_version" | tofu console | jq -r)
talos_vm_factory_id=$(echo "talos_image_factory_schematic.vm.id" | tofu console | jq -r)
talos_rpi_factory_id=$(echo "talos_image_factory_schematic.rpi.id" | tofu console | jq -r)
k8s_version=$(echo "var.kubernetes_version" | tofu console | jq -r)

talos_vm_image="factory.talos.dev/nocloud-installer-secureboot/${talos_vm_factory_id}:v${talos_version}"
talos_rpi_image="factory.talos.dev/metal-installer/${talos_rpi_factory_id}:v${talos_version}"

nodes=$(talosctl get members -n $control_node -o json | jq -r ".spec|if .operatingSystem|contains(\"${talos_version}\")|not then . else null end|.addresses[0]" | grep -v null)
for hostname in $nodes; do
    if [[ $(talosctl -n $hostname get disk) =~ "mmcblk" ]]; then
        talos_image=$talos_rpi_image
    else
        talos_image=$talos_vm_image
    fi
    talosctl upgrade -n $hostname --image $talos_image
done

if talosctl health -n $control_node --wait-timeout 15s > /dev/null 2>&1; then
    echo "Cluster successfully is healthy, continuing to k8s upgrade."
else
    echo "Cluster not healthy after upgrade, exiting."
    exit 1
fi

talosctl upgrade-k8s -n $control_node --to $k8s_version
