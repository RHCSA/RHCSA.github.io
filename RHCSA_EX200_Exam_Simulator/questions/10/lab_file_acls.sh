#!/bin/bash
# Objective 10: Manage security
# LAB: Control file access with ACLs (setfacl, getfacl)
# Host-machine terminal only.
# NOTE: ACLs are not an objective of the RHEL 10 exam (they were in the RHEL 8
# exam: "Create and use file access control lists"), so this lab is extra practice.
# NOTE: prepare_lab creates the users natasha, harry and sarah and the group
# devops (sarah is a member). The checks run commands as these users
# (runuser), so they test the real access. cleanup_lab removes all of it. The
# lab does not start if one of these users, the group or the files is
# already on the machine (it would delete them).

IS_LAB=true
LAB_ID="file_acls"

QUESTION="Control file access with ACLs: setfacl and getfacl (extra practice)"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=6

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_file_acls"
LAB_USERS="natasha harry sarah"
LAB_GROUP="devops"
LAB_PATHS="/var/tmp/fstab /srv/acl_shared /root/fstab_acl.txt"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Copy /etc/fstab to /var/tmp/fstab. The copy must belong to root:root, and nobody can run it"
TASK_1_ANSWER="When root copies a file, the copy belongs to root:root. The mode of /etc/fstab (644) gives nobody the x permission"
TASK_1_COMMAND_1="cp /etc/fstab /var/tmp/fstab"
TASK_1_COMMAND_2="ls -l /var/tmp/fstab"

# Task 2
TASK_2_QUESTION="User natasha must be able to read and write /var/tmp/fstab. Use an ACL, and do not change the owner, the group or the permissions for others"
TASK_2_ANSWER="setfacl -m u:<user>:<permissions> adds an ACL entry for one user. ls -l then shows a + after the permissions. getfacl shows all entries"
TASK_2_COMMAND_1="setfacl -m u:natasha:rw /var/tmp/fstab"
TASK_2_COMMAND_2="getfacl /var/tmp/fstab"

# Task 3
TASK_3_QUESTION="User harry must not be able to read or write /var/tmp/fstab. All other users must still be able to read it"
TASK_3_ANSWER="An ACL entry with no permissions (---) blocks one user. Linux checks the entry of the user before the permissions for others, so harry cannot read the file, but other users can"
TASK_3_COMMAND_1="setfacl -m u:harry:--- /var/tmp/fstab"
TASK_3_COMMAND_2="getfacl /var/tmp/fstab"

# Task 4
TASK_4_QUESTION="Members of the group devops must be able to create files in /srv/acl_shared. Each new file in that directory must also give read and write access to devops"
TASK_4_ANSWER="g:devops:rwx gives the group access to the directory itself. A default ACL (d:) does not change the directory: new files in it get the entry. A new file gets rw, not rwx, because a new file never gets x from the default ACL"
TASK_4_COMMAND_1="setfacl -m g:devops:rwx /srv/acl_shared"
TASK_4_COMMAND_2="setfacl -m d:g:devops:rwx /srv/acl_shared"
TASK_4_COMMAND_3="getfacl /srv/acl_shared"

# Task 5
TASK_5_QUESTION="/srv/acl_shared/report.txt has an ACL entry for harry. Remove this entry. Do not remove the file"
TASK_5_ANSWER="setfacl -x u:<user> removes the entry of one user. setfacl -b removes all ACL entries of a file"
TASK_5_COMMAND_1="setfacl -x u:harry /srv/acl_shared/report.txt"
TASK_5_COMMAND_2="getfacl /srv/acl_shared/report.txt"

# Task 6
TASK_6_QUESTION="Save the ACL of /var/tmp/fstab to /root/fstab_acl.txt"
TASK_6_ANSWER="getfacl writes the owner, the group and each ACL entry. You can use the file later with setfacl --restore"
TASK_6_COMMAND_1="getfacl /var/tmp/fstab > /root/fstab_acl.txt"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Remove the lab users, group and files. Only when this lab made them (also after an unfinished run of this lab)
_lab_cleanup() {
    local u
    [[ -f "$STATE_DIR/created" ]] || return 0
    for u in $LAB_USERS; do
        pkill -KILL -u "$u" &>/dev/null
        userdel -f -r "$u" &>/dev/null
    done
    groupdel "$LAB_GROUP" &>/dev/null
    rm -rf $LAB_PATHS
    rm -rf "$STATE_DIR"
}

# The ACL of $1 has the entry $2 (for example user:natasha:rw-)
_lab_has_acl() {
    getfacl -c "$1" 2>/dev/null | awk -v e="$2" '{ sub(/[[:space:]]+#effective:.*/, "") } $0 == e { f = 1 } END { exit !f }'
}

# Mode of $1 as a number (for example 664 -> 8#664)
_lab_mode() {
    local m
    m=$(stat -c %a "$1" 2>/dev/null) || return 1
    echo $((8#$m))
}

# The lab must not delete users, a group or files that it did not make
check_prerequisites() {
    local found="" u p
    PREREQ_OK=true
    if ! command -v setfacl &>/dev/null || ! command -v getfacl &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the setfacl and getfacl commands. Install them with: dnf install -y acl"
        return
    fi
    [[ -f "$STATE_DIR/created" ]] && return
    for u in $LAB_USERS; do
        id "$u" &>/dev/null && found+=" user $u,"
    done
    getent group "$LAB_GROUP" &>/dev/null && found+=" group $LAB_GROUP,"
    for p in $LAB_PATHS; do
        [[ -e "$p" ]] && found+=" $p,"
    done
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab creates and then deletes the users natasha, harry and sarah, the group devops, and ${LAB_PATHS// /, }. These are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    _lab_cleanup

    echo -e "  ${DIM}• Creating the users natasha, harry and sarah, and the group devops...${RESET}"
    mkdir -p "$STATE_DIR"
    touch "$STATE_DIR/created"
    groupadd "$LAB_GROUP"
    useradd -m natasha
    useradd -m harry
    useradd -m -G "$LAB_GROUP" sarah

    echo -e "  ${DIM}• Creating /srv/acl_shared and a file with an ACL entry for harry...${RESET}"
    mkdir -p /srv/acl_shared
    chown root:root /srv/acl_shared
    chmod 755 /srv/acl_shared
    echo "Quarterly report" > /srv/acl_shared/report.txt
    chmod 644 /srv/acl_shared/report.txt
    setfacl -m u:harry:rw /srv/acl_shared/report.txt
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local mode f="/var/tmp/fstab" d="/srv/acl_shared" new

    # Task 0: an exact copy of /etc/fstab, owned by root:root, with no x for anyone
    mode=$(_lab_mode "$f")
    if [[ -n "$mode" && "$(stat -c %U:%G "$f" 2>/dev/null)" == "root:root" ]] && (( (mode & 0111) == 0 )) \
        && cmp -s /etc/fstab "$f"; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: an ACL entry gives natasha rw, and others still cannot write
    if [[ -n "$mode" ]] && (( (mode & 02) == 0 )) && _lab_has_acl "$f" "user:natasha:rw-" \
        && runuser -u natasha -- test -r "$f" && runuser -u natasha -- test -w "$f"; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: harry can neither read nor write, and other users (sarah) can still read
    if _lab_has_acl "$f" "user:harry:---" \
        && ! runuser -u harry -- test -r "$f" && ! runuser -u harry -- test -w "$f" \
        && runuser -u sarah -- test -r "$f"; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: a test file that root creates gets rw for devops, and sarah (devops) can create files
    new="$d/.rhcsa_lab_check"
    if _lab_has_acl "$d" "group:devops:rwx" && touch "$new" 2>/dev/null \
        && runuser -u sarah -- test -w "$new" \
        && runuser -u sarah -- touch "$d/.rhcsa_lab_check_sarah" &>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi
    rm -f "$new" "$d/.rhcsa_lab_check_sarah"

    # Task 4: report.txt is still there, and its ACL has no entry for harry
    if [[ -f "$d/report.txt" ]] && ! getfacl -c "$d/report.txt" 2>/dev/null | grep -q '^user:harry:'; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi

    # Task 5: the saved getfacl output has the entries for natasha and harry
    if grep -q '^user:natasha:rw-' /root/fstab_acl.txt 2>/dev/null && grep -q '^user:harry:---' /root/fstab_acl.txt 2>/dev/null; then
        TASK_STATUS[5]="true"
    else
        TASK_STATUS[5]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing the lab users, group and files...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
