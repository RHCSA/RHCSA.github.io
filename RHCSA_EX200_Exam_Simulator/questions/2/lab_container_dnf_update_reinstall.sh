#!/bin/bash
# Objective 2: Manage software
# LAB: List updates, repair a package with dnf reinstall, and undo a dnf transaction (container-only terminal)
# NOTE: same pattern as lab_container_remove_httpd.sh: prepare_lab attaches the
# terminal to the container, then installs nano in it and deletes /etc/nanorc.
# The other dnf labs of this objective cover install, remove, search, info,
# provides, groups, the update of all packages, RPM files and repositories.

IS_LAB=true
LAB_ID="container_dnf_update_reinstall"

QUESTION="List the available updates, repair a package with dnf reinstall, and undo a dnf transaction."
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=5

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="List the installed packages that have an update available, and save the list to /root/updates.txt"
TASK_1_ANSWER="dnf check-update lists the packages that have a newer version in the repositories. Its exit status is 100 when updates are available, and 0 when there are none. dnf list --upgrades gives the same list. dnf update with a package name updates only that package (for example dnf update kernel), and dnf update without a name updates all packages"
TASK_1_COMMAND_1="dnf check-update > /root/updates.txt"
TASK_1_COMMAND_2="cat /root/updates.txt"

# Task 2
TASK_2_QUESTION="The file /etc/nanorc was deleted by mistake. Find the package that provides this file, and save the output to /root/nanorc_package.txt"
TASK_2_ANSWER="dnf provides finds the package that has a file, also when the file is not on the system. rpm -qf works only for a file that is on the system"
TASK_2_COMMAND_1="dnf provides /etc/nanorc > /root/nanorc_package.txt"
TASK_2_COMMAND_2="cat /root/nanorc_package.txt"

# Task 3
TASK_3_QUESTION="Verify the files of the nano package with rpm -V, and save the output to /root/nano_verify.txt"
TASK_3_ANSWER="rpm -V compares the installed files with the RPM database, and shows only the files that are different. missing means that the file is not on the system, and c marks a configuration file. No output means that all the files are correct"
TASK_3_COMMAND_1="rpm -V nano > /root/nano_verify.txt"
TASK_3_COMMAND_2="cat /root/nano_verify.txt"

# Task 4
TASK_4_QUESTION="Repair the nano package: reinstall it, so that /etc/nanorc is back. Then verify the package again"
TASK_4_ANSWER="dnf reinstall installs the same version of the package again, and puts back the missing files. After that, rpm -V nano shows nothing"
TASK_4_COMMAND_1="dnf reinstall -y nano"
TASK_4_COMMAND_2="rpm -V nano"

# Task 5
TASK_5_QUESTION="Install the package tree. Then undo this installation with the dnf history"
TASK_5_ANSWER="dnf history lists the transactions with their ID, and dnf history info with an ID shows the details of one transaction. dnf history undo with an ID (or last) reverses one transaction: here it removes tree again"
TASK_5_COMMAND_1="dnf install -y tree"
TASK_5_COMMAND_2="dnf history"
TASK_5_COMMAND_3="dnf history undo last -y"

CONTAINER_NAME="rhcsa_lab_container_dnf_reinstall"
CONTAINER_IMAGE="rockylinux/rockylinux:10-ubi-init"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Prepare the lab environment
# Docker and the container image are already installed/pulled by the simulator
# installer. This starts the container, attaches the terminal to it, then
# installs nano and deletes /etc/nanorc, so that the student repairs the package.
prepare_lab() {
    echo -e "  ${DIM}• Removing any previous container...${RESET}"
    docker rm -f "$CONTAINER_NAME" &>/dev/null

    echo -e "  ${DIM}• Starting container (${CONTAINER_IMAGE})...${RESET}"
    # --privileged + the cgroup mount are required for systemd to run as PID 1 inside the container
    docker run -d --name "$CONTAINER_NAME" --privileged --cgroupns=host \
        -v /sys/fs/cgroup:/sys/fs/cgroup:rw "$CONTAINER_IMAGE" /usr/sbin/init &>/dev/null
    sleep 2

    # Attach the terminal first, so that a slow dnf install never leaves it on the host shell
    tmux send-keys -t rhcsa-terminal:lab_main "clear; docker exec -it $CONTAINER_NAME bash" Enter 2>/dev/null

    echo -e "  ${DIM}• Installing nano and deleting /etc/nanorc in the container...${RESET}"
    docker exec "$CONTAINER_NAME" dnf install -y nano &>/dev/null
    docker exec "$CONTAINER_NAME" rm -f /etc/nanorc &>/dev/null
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local saved name ok

    # Task 0: the saved list has each package that has an update now (from the dnf cache)
    ok=false
    if docker exec "$CONTAINER_NAME" test -f /root/updates.txt &>/dev/null; then
        ok=true
        saved=$(docker exec "$CONTAINER_NAME" cat /root/updates.txt 2>/dev/null)
        while read -r name; do
            [[ -n "$name" ]] && ! grep -qF -- "$name" <<< "$saved" && ok=false
        done < <(docker exec "$CONTAINER_NAME" dnf -q -C list --upgrades 2>/dev/null \
            | awk 'NF >= 3 && $1 ~ /\./ { n = $1; sub(/\.[^.]*$/, "", n); print n }')
    fi
    TASK_STATUS[0]=$ok

    # Task 1: the saved output names the package nano
    if docker exec "$CONTAINER_NAME" grep -qw nano /root/nanorc_package.txt &>/dev/null; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: the saved rpm -V output shows that /etc/nanorc is missing
    if docker exec "$CONTAINER_NAME" grep -q 'missing.*/etc/nanorc' /root/nano_verify.txt &>/dev/null; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: /etc/nanorc is back, and rpm -V finds no difference in nano
    if docker exec "$CONTAINER_NAME" test -f /etc/nanorc &>/dev/null \
        && docker exec "$CONTAINER_NAME" rpm -V nano &>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: tree is not installed, and the history has an install of tree and a later undo
    if docker exec "$CONTAINER_NAME" rpm -q tree &>/dev/null; then
        TASK_STATUS[4]="false"
    elif docker exec "$CONTAINER_NAME" dnf history list 2>/dev/null | awk -F'|' '
            { id = $1 + 0 }
            id > 0 && $2 ~ /tree/ && $4 ~ /Install/ && (inst == 0 || id < inst) { inst = id }
            id > 0 && $2 ~ /history +undo/ && id > undo { undo = id }
            END { exit !(inst > 0 && undo > inst) }'; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing container...${RESET}"
    docker rm -f "$CONTAINER_NAME" &>/dev/null
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
