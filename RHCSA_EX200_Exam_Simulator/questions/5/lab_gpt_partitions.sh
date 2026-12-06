#!/bin/bash
# Objective 5: Configure local storage
# LAB: List, create, and delete partitions on a GPT disk
# Host-machine terminal only. Needs 1 spare disk (no partitions, not mounted,
# not used as swap, 2 GB or more).
# NOTE: prepare_lab and cleanup_lab wipe the spare disk.
# NOTE: Task 2 stays complete after Task 4 deletes partition 2 (a marker file
# in STATE_DIR), so all tasks can pass at the same time.

IS_LAB=true
LAB_ID="gpt_partitions"

QUESTION="List, create, and delete partitions on a GPT disk"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=4

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_gpt_partitions"
MIN_DISK_SIZE_GB=2

# =============================================================================
# DISK DISCOVERY - find 1 spare disk (not the one holding /)
# =============================================================================

# Whole disks that are safe to use: no partitions, nothing in the disk's tree
# mounted or used as swap, and MIN_DISK_SIZE_GB or more
_lab_find_spare_disks() {
    lsblk -dnb -o NAME,TYPE,SIZE 2>/dev/null | while read -r name type size; do
        [[ "$type" == "disk" && "$name" != zram* ]] || continue
        lsblk -n -o TYPE "/dev/$name" 2>/dev/null | grep -q '^part$' && continue
        lsblk -n -o MOUNTPOINT "/dev/$name" 2>/dev/null | grep -qE '\S' && continue
        [[ $((size / 1024 / 1024 / 1024)) -ge $MIN_DISK_SIZE_GB ]] && echo "/dev/$name"
    done
}

# DISK1: the disk that prepare_lab selected, or the first spare disk before that.
# PART1/PART2: its partitions (nvme0n1 -> nvme0n1p1, sdb -> sdb1)
_lab_load_disk() {
    local p=""
    DISK1=$(cat "$STATE_DIR/disk" 2>/dev/null)
    [[ -n "$DISK1" ]] || DISK1=$(_lab_find_spare_disks | head -n1)
    [[ -n "$DISK1" ]] || DISK1="<disk1>"
    [[ "$DISK1" =~ [0-9]$ ]] && p="p"
    PART1="${DISK1}${p}1"
    PART2="${DISK1}${p}2"
}
_lab_load_disk

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Create a new GPT partition table on ${DISK1}"
TASK_1_ANSWER="mklabel gpt writes an empty GPT partition table. With fdisk ${DISK1} instead: g (new GPT table), then w (write)"
TASK_1_COMMAND_1="parted -s ${DISK1} mklabel gpt"

# Task 2
TASK_2_QUESTION="On ${DISK1}, create partition 1 with a size of 500 MiB and partition 2 with a size of 1 GiB"
TASK_2_ANSWER="parted mkpart takes a name, a file system type, a start and an end. The file system type only sets the partition type, it does not format the partition. With fdisk instead: n, Enter, Enter, +500M, then n, Enter, Enter, +1G, then w"
TASK_2_COMMAND_1="parted -s ${DISK1} mkpart part1 xfs 1MiB 501MiB"
TASK_2_COMMAND_2="parted -s ${DISK1} mkpart part2 xfs 501MiB 1525MiB"

# Task 3
TASK_3_QUESTION="List the partitions of ${DISK1}, and save the output to /tmp/partitions.txt"
TASK_3_ANSWER="parted print shows the partition table with the number, start, end, size and name of each partition. lsblk ${DISK1} and fdisk -l ${DISK1} also list the partitions"
TASK_3_COMMAND_1="parted ${DISK1} print > /tmp/partitions.txt"

# Task 4
TASK_4_QUESTION="Delete partition 2 from ${DISK1}. Keep partition 1"
TASK_4_ANSWER="parted rm takes the number of the partition. With fdisk instead: d, 2, then w. lsblk shows the result"
TASK_4_COMMAND_1="parted -s ${DISK1} rm 2"
TASK_4_COMMAND_2="lsblk ${DISK1}"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Nothing from the disk is mounted
_lab_disk_is_free() {
    ! lsblk -n -o MOUNTPOINT "$1" 2>/dev/null | grep -vxF '[SWAP]' | grep -qE '\S'
}

# Remove LVM, partition and file system signatures from the disk
_lab_wipe_disk() {
    local vg dev
    for dev in $(lsblk -lnpo NAME "$1" 2>/dev/null); do
        swapoff "$dev" &>/dev/null
    done
    for vg in $(pvs --noheadings -o vg_name "$1" 2>/dev/null); do
        lvremove -f "$vg" &>/dev/null
        vgremove -f "$vg" &>/dev/null
    done
    pvremove -ff -y "$1" &>/dev/null
    for dev in $(lsblk -lnpo NAME,TYPE "$1" 2>/dev/null | awk '$2 == "part" { print $1 }'); do
        wipefs -a "$dev" &>/dev/null
    done
    wipefs -a "$1" &>/dev/null
}

# Wipe the lab disk (also after an unfinished run of this lab)
_lab_cleanup() {
    local disk
    disk=$(cat "$STATE_DIR/disk" 2>/dev/null)
    if [[ -b "$disk" ]] && _lab_disk_is_free "$disk"; then
        _lab_wipe_disk "$disk"
    fi
    rm -f /tmp/partitions.txt
    rm -rf "$STATE_DIR"
}

# Size in bytes of each partition of $1, one per line, in partition order
_lab_part_sizes() {
    lsblk -lnbpo NAME,TYPE,SIZE "$1" 2>/dev/null | awk '$2 == "part" { print $3 }'
}

# $1 is between 95% and 105% of $2 bytes
_lab_size_near() {
    [[ -n "$1" ]] && (( $1 * 100 >= $2 * 95 && $1 * 100 <= $2 * 105 ))
}

# Verify 1 spare disk exists before starting. If not, the web UI shows this
# message and never starts the lab.
check_prerequisites() {
    PREREQ_OK=true
    if [[ ! -b "$(cat "$STATE_DIR/disk" 2>/dev/null)" && -z "$(_lab_find_spare_disks)" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs 1 extra disk of ${MIN_DISK_SIZE_GB} GB or more: not the disk that holds /, with no partitions, and not mounted or used as swap. No such disk was found on this machine. Add a disk and try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    _lab_cleanup

    echo -e "  ${DIM}• Detecting a spare disk...${RESET}"
    DISK1=$(_lab_find_spare_disks | head -n1)
    if [[ -z "$DISK1" ]]; then
        echo -e "  ${RED}✗ No spare disk found${RESET}"
        return
    fi
    mkdir -p "$STATE_DIR"
    echo "$DISK1" > "$STATE_DIR/disk"

    echo -e "  ${DIM}• Wiping any existing data on ${DISK1}...${RESET}"
    _lab_wipe_disk "$DISK1"
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local pttype sizes count
    pttype=$(blkid -p -o value -s PTTYPE "$DISK1" 2>/dev/null)
    mapfile -t sizes < <(_lab_part_sizes "$DISK1")
    count=${#sizes[@]}

    # Task 0: GPT partition table on the disk
    if [[ "$pttype" == "gpt" ]]; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: two partitions, 500 MiB and 1 GiB. It stays complete after
    # Task 3 deletes partition 2.
    if [[ -f "$STATE_DIR/task2_done" ]]; then
        TASK_STATUS[1]="true"
    elif [[ "$pttype" == "gpt" && $count -eq 2 ]] \
        && _lab_size_near "${sizes[0]}" 524288000 && _lab_size_near "${sizes[1]}" 1073741824; then
        [[ -d "$STATE_DIR" ]] && touch "$STATE_DIR/task2_done"
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: the saved list shows both partitions (lsblk or fdisk -l names, or parted print numbers)
    if { grep -qF "${PART1##*/}" /tmp/partitions.txt && grep -qF "${PART2##*/}" /tmp/partitions.txt; } 2>/dev/null \
        || { grep -qE '^[[:space:]]*1[[:space:]]' /tmp/partitions.txt && grep -qE '^[[:space:]]*2[[:space:]]' /tmp/partitions.txt; } 2>/dev/null; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: partition 2 was made (Task 1) and is gone now, and partition 1 (500 MiB) is still there
    if [[ "${TASK_STATUS[1]}" == "true" && "$pttype" == "gpt" && $count -eq 1 ]] \
        && _lab_size_near "${sizes[0]}" 524288000; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi
}

# Cleanup the lab environment before exit - leave the disk blank
cleanup_lab() {
    echo -e "  ${DIM}• Wiping the lab disk...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
