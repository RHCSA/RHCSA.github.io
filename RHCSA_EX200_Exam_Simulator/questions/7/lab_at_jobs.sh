#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# LAB: Schedule one-time jobs with at, verify that they ran, and control access to at
# Host-machine terminal only.
# NOTE: prepare_lab creates the users adam and ben, backs up /etc/at.allow and
# /etc/at.deny, and stops and disables atd (the student starts it). cleanup_lab
# removes the at jobs that the lab made, the users and the files, and puts back
# the at files and the atd state. The lab does not start if adam or ben is
# already on this machine.

IS_LAB=true
LAB_ID="at_jobs"

QUESTION="Schedule one-time jobs with at, verify that they ran, and control access to at"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=6

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_at_jobs"
AT_SPOOL="/var/spool/at"
LAB_USERS="adam ben"
LAB_FILES="/root/at_job.txt /root/atq.txt /root/at_journal.txt"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Install the package at. Start the atd service now, and make it start at each boot"
TASK_1_ANSWER="atd runs the jobs of at and batch. When atd does not run, the jobs stay in the queue. A job that was due when the system was off runs when atd starts"
TASK_1_COMMAND_1="dnf install -y at"
TASK_1_COMMAND_2="systemctl enable --now atd"

# Task 2
TASK_2_QUESTION="Schedule a job that runs 2 minutes from now. The job must create the file /root/at_job.txt, and write the text this is my at job to the journal with the identifier test_job"
TASK_2_ANSWER="at reads the commands from its standard input. To type them, run at now + 2 minutes, type the commands, then press Ctrl+D. Other time formats: at 15:00, at 02:30 tomorrow, at now + 3 days. systemd-cat writes its standard input to the journal, and --identifier sets the identifier of the lines"
TASK_2_COMMAND_1="echo 'touch /root/at_job.txt; echo this is my at job | systemd-cat --identifier=test_job' | at now + 2 minutes"
TASK_2_COMMAND_2="atq"

# Task 3
TASK_3_QUESTION="Schedule a second job for 23:45 tomorrow, that runs the command logger EX200 deferred job. Then save the output of atq to /root/atq.txt"
TASK_3_ANSWER="atq lists the jobs in the queue: the job number, the date and time, the queue (a for at, b for batch) and the user. at -c with a job number shows the commands of the job, after the environment variables"
TASK_3_COMMAND_1="echo 'logger EX200 deferred job' | at 23:45 tomorrow"
TASK_3_COMMAND_2="atq > /root/atq.txt"

# Task 4
TASK_4_QUESTION="Remove the job of 23:45 tomorrow with atrm"
TASK_4_ANSWER="atrm with a job number removes that job from the queue: use atq to find the number, then for example atrm 2. The command below finds the number with at -c. A user can remove only his own jobs, and root can remove all jobs"
TASK_4_COMMAND_1="atq"
TASK_4_COMMAND_2="for j in \$(atq | cut -f1); do at -c \$j | grep -q 'EX200 deferred job' && atrm \$j; done"
TASK_4_COMMAND_3="atq"

# Task 5
TASK_5_QUESTION="Verify that the first job ran: /root/at_job.txt must exist. Then save the journal lines with the identifier test_job to /root/at_journal.txt"
TASK_5_ANSWER="When a job ran, atq does not show it any more. journalctl -t shows only the lines with this identifier. Without systemd-cat or logger, the output of a job goes to the mail of the user"
TASK_5_COMMAND_1="ls -l /root/at_job.txt"
TASK_5_COMMAND_2="journalctl -t test_job > /root/at_journal.txt"

# Task 6
TASK_6_QUESTION="Only the user adam (and root) must be able to use at, and the user ben must not use at. Configure /etc/at.allow and /etc/at.deny, then verify as adam and as ben"
TASK_6_ANSWER="If /etc/at.allow exists, only the users in it can use at, and at does not read /etc/at.deny. If only /etc/at.deny exists, all users can use at, except the users in it. root can always use at. at reads these files at each command, thus a restart of atd is not necessary"
TASK_6_COMMAND_1="echo adam > /etc/at.allow"
TASK_6_COMMAND_2="echo ben >> /etc/at.deny"
TASK_6_COMMAND_3="su - adam -c atq"
TASK_6_COMMAND_4="su - ben -c atq"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# The state directory is safe to use: a real directory (not a link) that only root can write
_lab_state_ok() {
    [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" && "$(stat -c '%u %a' "$STATE_DIR" 2>/dev/null)" == "0 700" ]]
}

_lab_done() {
    _lab_state_ok && [[ -f "$STATE_DIR/done_$1" ]]
}

_lab_set_done() {
    _lab_state_ok && touch "$STATE_DIR/done_$1"
}

# Print the time (seconds since 1970) of each pending at job that has all the texts $1, $2...
# The name of a job file in the spool is the queue, 5 hex digits of the job
# number and 8 hex digits of the start time in minutes
_lab_at_jobs_with() {
    local f n s ok
    for f in "$AT_SPOOL"/[a-z]*; do
        n=${f##*/}
        [[ -f "$f" && "$n" =~ ^[a-z][0-9a-f]{13}$ ]] || continue
        ok=1
        for s in "$@"; do
            grep -qF "$s" "$f" 2>/dev/null || ok=0
        done
        (( ok )) && echo $(( 16#${n:6:8} * 60 ))
    done
}

# Remove the at jobs that the lab made, the users and the files, and put back the at files and atd
_lab_cleanup() {
    local u f n
    if _lab_state_ok && [[ -f "$STATE_DIR/created" ]]; then
        if command -v atrm &>/dev/null; then
            for f in "$AT_SPOOL"/[a-z]*; do
                n=${f##*/}
                [[ -f "$f" && "$n" =~ ^[a-z][0-9a-f]{13}$ ]] || continue
                grep -qxF "$n" "$STATE_DIR/jobs_before" 2>/dev/null || atrm $(( 16#${n:1:5} )) &>/dev/null
            done
        fi
        for u in $LAB_USERS; do
            id "$u" &>/dev/null || continue
            pkill -KILL -u "$u" &>/dev/null
            userdel -f -r "$u" &>/dev/null
        done
        for f in at.allow at.deny; do
            if [[ -f "$STATE_DIR/$f" ]]; then
                cp -f "$STATE_DIR/$f" "/etc/$f"
            elif [[ "$f" == *.deny && -f "/etc/$f" ]]; then
                # The package installs an empty at.deny (the student can install at in this lab)
                : > "/etc/$f"
            else
                rm -f "/etc/$f"
            fi
        done
        if rpm -q at &>/dev/null; then
            if [[ "$(cat "$STATE_DIR/atd_enabled" 2>/dev/null)" == "enabled" ]]; then
                systemctl enable atd &>/dev/null
            else
                systemctl disable atd &>/dev/null
            fi
            if [[ "$(cat "$STATE_DIR/atd_active" 2>/dev/null)" == "active" ]]; then
                systemctl start atd &>/dev/null
            else
                systemctl stop atd &>/dev/null
            fi
        fi
    fi
    rm -f $LAB_FILES
    rm -rf "$STATE_DIR"
}

# The lab must not delete users that it did not make
check_prerequisites() {
    local found="" u
    PREREQ_OK=true
    _lab_state_ok && [[ -f "$STATE_DIR/created" ]] && return
    for u in $LAB_USERS; do
        id "$u" &>/dev/null && found+=" $u,"
    done
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab creates and then deletes the users adam and ben. These users are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    local f
    _lab_cleanup
    mkdir -m 700 "$STATE_DIR" || return

    echo -e "  ${DIM}• Backing up /etc/at.allow, /etc/at.deny and the atd state...${RESET}"
    for f in at.allow at.deny; do
        [[ -f "/etc/$f" ]] && cp -a "/etc/$f" "$STATE_DIR/$f"
    done
    systemctl is-enabled atd > "$STATE_DIR/atd_enabled" 2>/dev/null
    systemctl is-active atd > "$STATE_DIR/atd_active" 2>/dev/null
    : > "$STATE_DIR/jobs_before"
    for f in "$AT_SPOOL"/[a-z]*; do
        [[ -f "$f" ]] && echo "${f##*/}" >> "$STATE_DIR/jobs_before"
    done
    touch "$STATE_DIR/created"

    echo -e "  ${DIM}• Stopping atd (the student starts it)...${RESET}"
    systemctl disable --now atd &>/dev/null

    echo -e "  ${DIM}• Creating the users adam and ben...${RESET}"
    useradd -m adam &>/dev/null
    useradd -m ben &>/dev/null
    rm -f $LAB_FILES
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local t tomorrow

    # Task 0: at is installed, and atd runs now and starts at boot
    if rpm -q at &>/dev/null && [[ "$(systemctl is-enabled atd 2>/dev/null)" == "enabled" ]] \
        && [[ "$(systemctl is-active atd 2>/dev/null)" == "active" ]]; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: a pending job creates at_job.txt and uses systemd-cat, or the job already ran (stays done)
    if _lab_done 2 || [[ -n "$(_lab_at_jobs_with /root/at_job.txt systemd-cat test_job)" ]] \
        || { [[ -f /root/at_job.txt ]] && journalctl -q -t test_job 2>/dev/null | grep -q 'this is my at job'; }; then
        TASK_STATUS[1]="true"
        _lab_set_done 2
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: a job with the logger command starts tomorrow at 23:45, and the saved atq output shows it
    # (stays done when task 4 removes the job)
    tomorrow=$(date -d 'tomorrow 23:45' +%s 2>/dev/null)
    if ! _lab_done 3; then
        for t in $(_lab_at_jobs_with 'EX200 deferred job'); do
            if [[ -n "$tomorrow" ]] && (( t >= tomorrow - 60 && t <= tomorrow + 60 )) \
                && grep -q '23:45' /root/atq.txt 2>/dev/null; then
                _lab_set_done 3
            fi
        done
    fi
    if _lab_done 3; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the job of tomorrow was made, and it is not in the queue any more
    if _lab_done 3 && [[ -z "$(_lab_at_jobs_with 'EX200 deferred job')" ]]; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: the first job ran, and the saved journal lines have its text
    if [[ -f /root/at_job.txt ]] && grep -q 'this is my at job' /root/at_journal.txt 2>/dev/null; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi

    # Task 5: adam is in at.allow and ben in at.deny, adam can use at and ben cannot
    if grep -qx '[[:space:]]*adam[[:space:]]*' /etc/at.allow 2>/dev/null \
        && grep -qx '[[:space:]]*ben[[:space:]]*' /etc/at.deny 2>/dev/null \
        && runuser -u adam -- atq &>/dev/null && ! runuser -u ben -- atq &>/dev/null; then
        TASK_STATUS[5]="true"
    else
        TASK_STATUS[5]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing the lab at jobs and the users adam and ben, and restoring the at files and atd...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
