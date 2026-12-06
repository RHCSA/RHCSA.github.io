#!/bin/bash
# Objective 6: Create and configure file systems
# LAB: Diagnose and correct file permission problems
# Host-machine terminal only.
# NOTE: prepare_lab creates the users alice, bob and carol, the group devteam,
# and files with 4 permission problems. The checks run commands as these
# users (runuser), so they test the real access, not only the mode bits.
# cleanup_lab removes all of it. The lab does not start if one of these users,
# the group or the files is already on the machine (it would delete them).

IS_LAB=true
LAB_ID="fix_file_permissions"

QUESTION="Diagnose and correct file permission problems"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=4

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_fix_file_permissions"
LAB_USERS="alice bob carol"
LAB_GROUP="devteam"
LAB_PATHS="/srv/devteam /srv/reports /usr/local/bin/team-report"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="alice and bob are members of the group devteam, but they cannot create files in /srv/devteam. Correct this. Members of devteam must be able to create files in /srv/devteam, each new file must belong to the group devteam, and other users must have no access to the directory"
TASK_1_ANSWER="ls -ld shows that root:root owns the directory with mode 755. chgrp gives the directory to devteam. In mode 2770, the 2 (set-GID) makes each new file get the group of the directory, and 770 gives full access to the owner and the group and no access to others"
TASK_1_COMMAND_1="ls -ld /srv/devteam"
TASK_1_COMMAND_2="chgrp devteam /srv/devteam"
TASK_1_COMMAND_3="chmod 2770 /srv/devteam"

# Task 2
TASK_2_QUESTION="bob cannot change /srv/devteam/plan.txt, which alice made. Correct this, so that all members of devteam can read and write the file"
TASK_2_ANSWER="ls -l shows that the file belongs to the private group of alice, and that the group cannot write. Give the file to the group devteam, and add write permission for the group"
TASK_2_COMMAND_1="ls -l /srv/devteam/plan.txt"
TASK_2_COMMAND_2="chgrp devteam /srv/devteam/plan.txt"
TASK_2_COMMAND_3="chmod g+w /srv/devteam/plan.txt"

# Task 3
TASK_3_QUESTION="carol gets Permission denied when she reads /srv/reports/summary.txt. Correct this, so that all users can read the file. Other users must not be able to change or delete it"
TASK_3_ANSWER="The mode of the file is correct (644). To open a file, a user needs the x permission on each directory in the path. ls -ld /srv/reports shows that others have no access, so give others r and x on the directory, but not w"
TASK_3_COMMAND_1="ls -l /srv/reports/summary.txt"
TASK_3_COMMAND_2="ls -ld /srv/reports"
TASK_3_COMMAND_3="chmod o+rx /srv/reports"

# Task 4
TASK_4_QUESTION="Users get Permission denied when they run /usr/local/bin/team-report. Correct this, so that all users can run it. Other users must not be able to change it"
TASK_4_ANSWER="To run a script, a user needs the r and x permissions on it. ls -l shows that nobody has x. Add x for all users"
TASK_4_COMMAND_1="ls -l /usr/local/bin/team-report"
TASK_4_COMMAND_2="chmod a+x /usr/local/bin/team-report"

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

# Group of a new file that user $1 creates in directory $2 (fails if the user cannot create one)
_lab_new_file_group() {
    local f="$2/.rhcsa_lab_check_$1"
    runuser -u "$1" -- touch "$f" &>/dev/null || return 1
    stat -c %G "$f" 2>/dev/null
    rm -f "$f"
}

# Mode of $1 as a number (for example 2770 -> 8#2770)
_lab_mode() {
    local m
    m=$(stat -c %a "$1" 2>/dev/null) || return 1
    echo $((8#$m))
}

# The lab must not delete users, a group or files that it did not make
check_prerequisites() {
    local found="" u p
    PREREQ_OK=true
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
        PREREQ_MESSAGE="This lab creates and then deletes the users alice, bob and carol, the group devteam, and ${LAB_PATHS// /, }. These are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    _lab_cleanup

    echo -e "  ${DIM}• Creating the users alice, bob and carol, and the group devteam...${RESET}"
    mkdir -p "$STATE_DIR"
    touch "$STATE_DIR/created"
    groupadd "$LAB_GROUP"
    useradd -m -G "$LAB_GROUP" alice
    useradd -m -G "$LAB_GROUP" bob
    useradd -m carol

    echo -e "  ${DIM}• Creating files with permission problems...${RESET}"
    mkdir -p /srv/devteam /srv/reports
    chown root:root /srv/devteam /srv/reports
    chmod 755 /srv/devteam
    chmod 700 /srv/reports
    echo "Project plan: first draft" > /srv/devteam/plan.txt
    chown alice:alice /srv/devteam/plan.txt
    chmod 644 /srv/devteam/plan.txt
    echo "Monthly report: all systems OK" > /srv/reports/summary.txt
    chmod 644 /srv/reports/summary.txt
    printf '#!/bin/bash\necho Team report OK\n' > /usr/local/bin/team-report
    chmod 644 /usr/local/bin/team-report
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local mode

    # Task 0: devteam owns /srv/devteam, set-GID is on, the group has rwx and
    # others have no access. A real test: a file that alice creates gets the
    # group devteam, and carol cannot list the directory.
    mode=$(_lab_mode /srv/devteam)
    if [[ -n "$mode" && "$(stat -c %G /srv/devteam 2>/dev/null)" == "$LAB_GROUP" ]] \
        && (( (mode & 02000) && (mode & 070) == 070 && (mode & 07) == 0 )) \
        && [[ "$(_lab_new_file_group alice /srv/devteam)" == "$LAB_GROUP" ]] \
        && ! runuser -u carol -- ls /srv/devteam &>/dev/null; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: plan.txt belongs to devteam, and the group can read and write it
    mode=$(_lab_mode /srv/devteam/plan.txt)
    if [[ -n "$mode" && "$(stat -c %G /srv/devteam/plan.txt 2>/dev/null)" == "$LAB_GROUP" ]] \
        && (( (mode & 060) == 060 )); then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: carol can read summary.txt, but cannot write it or delete it (no w for others on the directory)
    mode=$(_lab_mode /srv/reports)
    if [[ -n "$mode" ]] && (( (mode & 02) == 0 )) \
        && runuser -u carol -- cat /srv/reports/summary.txt &>/dev/null \
        && ! runuser -u carol -- test -w /srv/reports/summary.txt; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: carol can run team-report, and others cannot write it
    mode=$(_lab_mode /usr/local/bin/team-report)
    if [[ -n "$mode" ]] && (( (mode & 02) == 0 )) \
        && [[ "$(runuser -u carol -- /usr/local/bin/team-report 2>/dev/null)" == "Team report OK" ]]; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing the lab users, group and files...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
