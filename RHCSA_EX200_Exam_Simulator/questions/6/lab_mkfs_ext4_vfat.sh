#!/bin/bash
# Objective 6: Create and configure file systems
# LAB: Create ext4 and vfat file systems and mount them persistently
# Host-machine terminal only. Needs 1 spare disk (no partitions, not mounted,
# not used as swap, 3 GB or more).
# NOTE: prepare_lab wipes the spare disk, makes 2 GPT partitions of 1 GiB on
# it and backs up /etc/fstab. cleanup_lab unmounts them, puts back
# /etc/fstab and wipes the disk.

IS_LAB=true
LAB_ID="mkfs_ext4_vfat"

QUESTION="Create ext4 and vfat file systems and mount them persistently"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=4

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_mkfs_ext4_vfat"
MIN_DISK_SIZE_GB=3
EXT4_DIR="/mnt/ext4data"
VFAT_DIR="/mnt/vfatdata"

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
TASK_1_QUESTION="Create an ext4 file system on ${PART1}"
TASK_1_ANSWER="mkfs.ext4 formats the partition with ext4. mkfs -t ext4 does the same"
TASK_1_COMMAND_1="mkfs.ext4 ${PART1}"

# Task 2
TASK_2_QUESTION="Create a vfat file system on ${PART2}"
TASK_2_ANSWER="mkfs.vfat formats the partition with vfat (FAT32 on a partition of this size). The command is in the dosfstools package"
TASK_2_COMMAND_1="mkfs.vfat ${PART2}"

# Task 3
TASK_3_QUESTION="Mount ${PART1} on ${EXT4_DIR} and ${PART2} on ${VFAT_DIR}. Both must mount at each boot. Use the UUIDs in /etc/fstab"
TASK_3_ANSWER="A vfat UUID is short (for example 1A2B-3C4D), but you use it in the same way: UUID=<uuid> <mount point> <type> defaults 0 0. You can also add the lines with vim. mount -a mounts each line in /etc/fstab, so it also tests the new lines. umount <mount point> unmounts a file system"
TASK_3_COMMAND_1="mkdir -p ${EXT4_DIR} ${VFAT_DIR}"
TASK_3_COMMAND_2="echo UUID=\$(blkid -s UUID -o value ${PART1}) ${EXT4_DIR} ext4 defaults 0 0 >> /etc/fstab"
TASK_3_COMMAND_3="echo UUID=\$(blkid -s UUID -o value ${PART2}) ${VFAT_DIR} vfat defaults 0 0 >> /etc/fstab"
TASK_3_COMMAND_4="systemctl daemon-reload"
TASK_3_COMMAND_5="mount -a"

# Task 4
TASK_4_QUESTION="Check the file systems. Save the output of df -hT ${EXT4_DIR} ${VFAT_DIR} to /tmp/fs_check.txt"
TASK_4_ANSWER="df -hT shows the type, the size and the mount point of each file system. lsblk -f ${DISK1} also shows the types and the UUIDs"
TASK_4_COMMAND_1="df -hT ${EXT4_DIR} ${VFAT_DIR} > /tmp/fs_check.txt"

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

# Unmount the lab file systems, put back /etc/fstab and wipe the lab disk (also after an unfinished run of this lab)
_lab_cleanup() {
    local disk
    disk=$(cat "$STATE_DIR/disk" 2>/dev/null)
    umount "$EXT4_DIR" &>/dev/null
    umount "$VFAT_DIR" &>/dev/null
    if [[ -f "$STATE_DIR/fstab" ]]; then
        cp -f "$STATE_DIR/fstab" /etc/fstab
        systemctl daemon-reload &>/dev/null
    fi
    rmdir "$EXT4_DIR" "$VFAT_DIR" &>/dev/null
    if [[ -b "$disk" ]] && _lab_disk_is_free "$disk"; then
        _lab_wipe_disk "$disk"
    fi
    rm -f /tmp/fs_check.txt
    rm -rf "$STATE_DIR"
}

# $1 is mounted on $2 with the file system type $3
_lab_mounted() {
    local src type
    read -r src type < <(findmnt -n -o SOURCE,FSTYPE --mountpoint "$2" 2>/dev/null)
    [[ -n "$src" && "$type" == "$3" && "$(readlink -f "$src" 2>/dev/null)" == "$(readlink -f "$1" 2>/dev/null)" ]]
}

# /etc/fstab has a UUID line that mounts $1 on $2 with the type $3
_lab_in_fstab() {
    local real spec mp type rest
    real=$(readlink -f "$1" 2>/dev/null) || return 1
    while read -r spec mp type rest; do
        spec=${spec//\"/}
        [[ "$spec" == UUID=* && "${mp%/}" == "$2" && "$type" == "$3" ]] || continue
        [[ "$(readlink -f "$(findfs "$spec" 2>/dev/null)" 2>/dev/null)" == "$real" ]] && return 0
    done < /etc/fstab
    return 1
}

# Verify 1 spare disk and the mkfs tools exist before starting. If not, the
# web UI shows this message and never starts the lab.
check_prerequisites() {
    PREREQ_OK=true
    if [[ ! -b "$(cat "$STATE_DIR/disk" 2>/dev/null)" && -z "$(_lab_find_spare_disks)" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs 1 extra disk of ${MIN_DISK_SIZE_GB} GB or more: not the disk that holds /, with no partitions, and not mounted or used as swap. No such disk was found on this machine. Add a disk and try again."
    elif ! command -v mkfs.vfat &>/dev/null || ! command -v parted &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the mkfs.vfat and parted commands. Install them with: dnf install -y dosfstools parted"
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
    _lab_load_disk

    echo -e "  ${DIM}• Wiping ${DISK1} and making 2 partitions of 1 GiB...${RESET}"
    _lab_wipe_disk "$DISK1"
    parted -s "$DISK1" mklabel gpt mkpart data1 1MiB 1025MiB mkpart data2 1025MiB 2049MiB &>/dev/null
    udevadm settle &>/dev/null
    wipefs -a "$PART1" &>/dev/null
    wipefs -a "$PART2" &>/dev/null

    echo -e "  ${DIM}• Backing up /etc/fstab...${RESET}"
    cp -f /etc/fstab "$STATE_DIR/fstab"
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    # Task 0: ext4 on partition 1
    if [[ "$(blkid -p -o value -s TYPE "$PART1" 2>/dev/null)" == "ext4" ]]; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: vfat on partition 2
    if [[ "$(blkid -p -o value -s TYPE "$PART2" 2>/dev/null)" == "vfat" ]]; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: both are mounted now, and /etc/fstab mounts both by UUID
    if _lab_mounted "$PART1" "$EXT4_DIR" ext4 && _lab_mounted "$PART2" "$VFAT_DIR" vfat \
        && _lab_in_fstab "$PART1" "$EXT4_DIR" ext4 && _lab_in_fstab "$PART2" "$VFAT_DIR" vfat; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the saved df -hT output shows both file systems on their mount points
    if awk -v d="$EXT4_DIR" '$2 == "ext4" && $NF == d { f = 1 } END { exit !f }' /tmp/fs_check.txt 2>/dev/null \
        && awk -v d="$VFAT_DIR" '$2 == "vfat" && $NF == d { f = 1 } END { exit !f }' /tmp/fs_check.txt 2>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi
}

# Cleanup the lab environment before exit - leave the disk blank
cleanup_lab() {
    echo -e "  ${DIM}• Unmounting, restoring /etc/fstab and wiping the disk...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
