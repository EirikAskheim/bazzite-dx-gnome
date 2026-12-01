# libvirt / QEMU setup (baked into the image by recipes/recipe.yml).
# - tmpfiles.d/libvirt.conf relabels /var/lib/libvirt on every boot so
#   virtnetworkd can create /var/lib/libvirt/dnsmasq (the "Permission
#   denied" that keeps the `default` NAT network `inactive`).
# - libvirt-default-network.service starts + autostarts the `default`
#   network on boot; enabled by default via system-preset.
# - The recipe also installs libvirt-daemon-config-network (ships
#   /etc/libvirt/qemu/networks/default.xml) so the network exists on a
#   fresh image, plus dnsmasq for the NAT DHCP server.
# This recipe fixes a broken host in place and creates the Ubuntu VM.
# It is idempotent: safe to re-run after rebasing or if the network is
# already active. It never touches existing VM disk images.
#
# Usage:
#   ujust libvirt-fix            # repair labels + start default network
#   ujust libvirt-vm-ubuntu      # fix, then create ubuntu-26.04 VM from ~/Downloads ISO
#
# Note on `ujust --list`: just uses the LAST line of the comment block above a
# recipe as its description, so the summary goes last in these blocks.

# Repair SELinux labels and (re)start the default NAT network.
libvirt-fix:
    #!/usr/bin/env bash
    set -euo pipefail

    echo "Relabeling /var/lib/libvirt (fixes dnsmasq Permission denied)..."
    sudo restorecon -Rv /var/lib/libvirt

    echo "Ensuring virtnetworkd is running..."
    sudo systemctl enable --now virtnetworkd.socket virtnetworkd.service 2>/dev/null || \
        sudo systemctl restart virtnetworkd.service

    echo "Starting + autostarting the default network..."
    sudo virsh net-start default 2>/dev/null || true
    sudo virsh net-autostart default
    sudo virsh net-list --all
    echo
    ip addr show virbr0 || echo "virbr0 not up yet — check: sudo journalctl -u virtnetworkd --no-pager | tail -20"

# Fix the network, then create the ubuntu-26.04 VM from the Downloads ISO.
libvirt-vm-ubuntu:
    #!/usr/bin/env bash
    set -euo pipefail

    ujust libvirt-fix

    ISO="$HOME/Downloads/ubuntu-26.04.1-desktop-amd64.iso"
    if [ ! -f "${ISO}" ]; then
        echo "ISO not found at ${ISO}" >&2
        exit 1
    fi
    DEST="/var/lib/libvirt/images/$(basename "${ISO}")"
    echo "Staging ISO where qemu:///system can read it..."
    sudo cp -n "${ISO}" "${DEST}"
    sudo chown qemu:qemu "${DEST}"

    echo "Creating VM ubuntu-26.04 (osinfo ubuntu25.10, 8 vCPU, 8 GiB RAM, 40 GiB disk)..."
    sudo virt-install \
        --connect qemu:///system \
        --name ubuntu-26.04 \
        --memory 8192 \
        --vcpus 8 \
        --os-variant ubuntu25.10 \
        --disk size=40,pool=default,bus=virtio \
        --cdrom "${DEST}" \
        --network network=default,model=virtio \
        --graphics spice \
        --video virtio \
        --boot cdrom,hd

# Show libvirt network + daemon state for debugging.
libvirt-status:
    #!/usr/bin/env bash
    sudo virsh net-list --all || true
    echo
    ip addr show virbr0 || true
    echo
    systemctl status virtnetworkd libvirt-default-network --no-pager || true
