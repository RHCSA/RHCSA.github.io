#!/bin/bash
# Objective 6: Create and configure file systems
# LAB: Configure an NFS server, then mount its share (container-only terminal)
# NOTE: same pattern as questions/2/lab_container_install_httpd.sh: prepare_lab
# attaches the single default terminal to the container.
# NOTE: the NFS server and client in the container use the host kernel, so
# prepare_lab loads the nfsd module on the host. SELinux needs no change: the
# privileged container runs unconfined. Do not run setenforce in it, because
# that changes the host.
# NOTE: the kernel NFS server cannot export the overlay root of a container.
# Thus /srv in the container is a host directory (in STATE_DIR), which the
# container also has under /exports, and prepare_lab sets the hidden server
# option rootdir=/exports: the server uses /exports/srv/nfs_share, which is the
# same directory as /srv/nfs_share.
# NOTE: EX200 does not ask you to set up an NFS server (the exam has one).
# Tasks 5 and 6, which mount and use the share, are exam objectives.

IS_LAB=true
LAB_ID="container_nfs_server"

QUESTION="Configure an NFS server, then mount its share persistently"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=6

CONTAINER_NAME="rhcsa_lab_container_nfs"
CONTAINER_IMAGE="rockylinux/rockylinux:10-ubi-init"
SHARE_DIR="/srv/nfs_share"
MOUNT_DIR="/mnt/nfs_client"
STATE_DIR="/var/tmp/.rhcsa_lab_container_nfs"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="This terminal is inside a Rocky Linux 10 container. Install the package for the NFS server"
TASK_1_ANSWER="The nfs-utils package has the NFS server and the NFS client tools"
TASK_1_COMMAND_1="dnf install -y nfs-utils"

# Task 2
TASK_2_QUESTION="Create the directory /srv/nfs_share, with the owner nobody:nobody and the mode 755. Share it read-write with all clients in /etc/exports"
TASK_2_ANSWER="An /etc/exports line has the directory, then the clients with the options in parentheses, with no space before the parentheses: /srv/nfs_share *(rw,sync). The asterisk means all clients. On a real server, give a network, for example 192.168.2.0/24(rw,sync)"
TASK_2_COMMAND_1="mkdir -p /srv/nfs_share"
TASK_2_COMMAND_2="chown nobody:nobody /srv/nfs_share"
TASK_2_COMMAND_3="chmod 755 /srv/nfs_share"
TASK_2_COMMAND_4="echo '/srv/nfs_share *(rw,sync)' >> /etc/exports"

# Task 3
TASK_3_QUESTION="Start the NFS server now and make it start at each boot. Then export the share"
TASK_3_ANSWER="showmount in the next task needs rpcbind. exportfs -rav reads /etc/exports again and shows each export. On a real server, also open the firewall: firewall-cmd --permanent --add-service={nfs,rpc-bind,mountd}, then firewall-cmd --reload"
TASK_3_COMMAND_1="systemctl enable --now rpcbind"
TASK_3_COMMAND_2="systemctl enable --now nfs-server"
TASK_3_COMMAND_3="exportfs -rav"

# Task 4
TASK_4_QUESTION="Check the exports that the server offers. Save the output of showmount -e localhost to /root/showmount.txt"
TASK_4_ANSWER="showmount -e asks a server for its export list. On a client, use the name of the server instead of localhost"
TASK_4_COMMAND_1="showmount -e localhost > /root/showmount.txt"

# Task 5
TASK_5_QUESTION="Mount the share localhost:/srv/nfs_share on /mnt/nfs_client. It must mount at each boot"
TASK_5_ANSWER="An NFS line in /etc/fstab starts with server:/directory. The _netdev option makes the system wait for the network before it mounts the share. mount -a tests the new line"
TASK_5_COMMAND_1="mkdir -p /mnt/nfs_client"
TASK_5_COMMAND_2="echo 'localhost:/srv/nfs_share /mnt/nfs_client nfs defaults,_netdev 0 0' >> /etc/fstab"
TASK_5_COMMAND_3="systemctl daemon-reload"
TASK_5_COMMAND_4="mount -a"

# Task 6
TASK_6_QUESTION="As root, create the file /mnt/nfs_client/hello.txt. Then look at the owner of /srv/nfs_share/hello.txt on the server side"
TASK_6_ANSWER="The default export option root_squash changes root on the client to the user nobody, so the new file belongs to nobody. That is why the share directory belongs to nobody"
TASK_6_COMMAND_1="echo hello > /mnt/nfs_client/hello.txt"
TASK_6_COMMAND_2="ls -l /srv/nfs_share/hello.txt"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Run a command in the lab container
_lab_c() {
    docker exec "$CONTAINER_NAME" "$@" 2>/dev/null
}

# Unmount the share first: removing a container with an active NFS mount can hang
_lab_remove_container() {
    docker exec "$CONTAINER_NAME" umount -f -l "$MOUNT_DIR" &>/dev/null
    docker exec "$CONTAINER_NAME" systemctl stop nfs-server &>/dev/null
    docker rm -f "$CONTAINER_NAME" &>/dev/null
}

# The host kernel must have the NFS server, because the container uses it
check_prerequisites() {
    PREREQ_OK=true
    if ! modinfo nfsd &>/dev/null && ! grep -qw nfsd /proc/filesystems 2>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the nfsd kernel module on this machine, because the container uses the NFS server of the host kernel. The module was not found."
    fi
}

# Prepare the lab environment
# Docker and the container image are already installed/pulled by the simulator
# installer - this just starts the container and attaches the terminal to it.
prepare_lab() {
    echo -e "  ${DIM}• Removing any previous container...${RESET}"
    _lab_remove_container
    rm -rf "$STATE_DIR"

    echo -e "  ${DIM}• Loading the NFS server module on the host...${RESET}"
    modprobe nfsd &>/dev/null

    echo -e "  ${DIM}• Starting container (${CONTAINER_IMAGE})...${RESET}"
    mkdir -m 700 "$STATE_DIR" || return
    mkdir -m 755 "$STATE_DIR/exports" "$STATE_DIR/exports/srv"
    # --privileged + the cgroup mount are required for systemd to run as PID 1 inside the container
    docker run -d --name "$CONTAINER_NAME" --privileged --cgroupns=host \
        -v /sys/fs/cgroup:/sys/fs/cgroup:rw -v "$STATE_DIR/exports:/exports" -v "$STATE_DIR/exports/srv:/srv" \
        "$CONTAINER_IMAGE" /usr/sbin/init &>/dev/null
    sleep 2
    # The short grace time: new files do not wait 90 seconds after the server starts
    docker exec "$CONTAINER_NAME" bash -c 'mkdir -p /etc/nfs.conf.d && printf "[exports]\nrootdir=/exports\n[nfsd]\ngrace-time=10\n" > /etc/nfs.conf.d/rhcsa_lab.conf' &>/dev/null

    # Attach the single visible terminal straight into the
    # container so no host shell is ever shown for this lab
    tmux send-keys -t rhcsa-terminal:lab_main "clear; docker exec -it $CONTAINER_NAME bash" Enter 2>/dev/null
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local src type

    # Task 0: nfs-utils installed in the container
    if _lab_c rpm -q nfs-utils &>/dev/null; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: the directory is nobody:nobody 755, and an /etc/exports line shares it with rw
    if [[ "$(_lab_c stat -c '%U:%G %a' "$SHARE_DIR")" == "nobody:nobody 755" ]] \
        && _lab_c cat /etc/exports | awk -v d="$SHARE_DIR" '
            $1 == d || $1 == d "/" { for (i = 2; i <= NF; i++) if ($i ~ /\(([^)]*,)?rw(,[^)]*)?\)$/) f = 1 }
            END { exit !f }'; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: nfs-server is enabled and active, and the share is in the live export table
    # (rootdir: exportfs can show the path with /exports before it)
    if [[ "$(_lab_c systemctl is-enabled nfs-server)" == "enabled" && "$(_lab_c systemctl is-active nfs-server)" == "active" ]] \
        && _lab_c exportfs -v | grep -qE "^(/exports)?${SHARE_DIR}/?([[:space:]]|$)"; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the saved showmount output lists the share
    if _lab_c cat /root/showmount.txt | grep -qE "^(/exports)?${SHARE_DIR}/?([[:space:]]|$)"; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: the share is mounted now (nfs or nfs4), and an /etc/fstab line mounts it
    read -r src type < <(_lab_c findmnt -n -o SOURCE,FSTYPE --mountpoint "$MOUNT_DIR")
    if [[ ( "$src" == "localhost:$SHARE_DIR" || "$src" == "127.0.0.1:$SHARE_DIR" ) && "$type" == nfs* ]] \
        && _lab_c cat /etc/fstab | awk -v d="$SHARE_DIR" -v m="$MOUNT_DIR" '
            ($1 == "localhost:" d || $1 == "127.0.0.1:" d) && ($2 == m || $2 == m "/") && $3 ~ /^nfs4?$/ { f = 1 }
            END { exit !f }'; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi

    # Task 5: hello.txt is in the share and belongs to nobody, so root wrote it through the NFS mount
    if [[ "$(_lab_c stat -c %U "$SHARE_DIR/hello.txt")" == "nobody" ]]; then
        TASK_STATUS[5]="true"
    else
        TASK_STATUS[5]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing container...${RESET}"
    _lab_remove_container
    rm -rf "$STATE_DIR"
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
