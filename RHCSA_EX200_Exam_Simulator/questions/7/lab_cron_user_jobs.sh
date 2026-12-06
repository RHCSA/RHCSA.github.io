#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# LAB: Schedule user jobs with cron, verify that they ran, and control access to cron
# Host-machine terminal only.
# NOTE: prepare_lab creates the users hamid and dave, and starts crond if it
# does not run. cleanup_lab removes their crontabs and the users, puts back
# /etc/cron.allow and /etc/cron.deny, and puts back the crond state. The lab
# does not start if hamid or dave is already on this machine.

IS_LAB=true
LAB_ID="cron_user_jobs"

QUESTION="Schedule user jobs with cron, verify that they ran, and control access to cron"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=6

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_cron_user_jobs"
LAB_USERS="hamid dave"
LAB_FILES="/root/hamid_cron.txt /root/cron_runs.txt"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="As the user hamid, schedule a cron job that runs every 2 minutes and writes the message EX200 in progress to the system log with the logger command"
TASK_1_ANSWER="crontab -e -u hamid opens the crontab of hamid in vi: add the line */2 * * * * logger EX200 in progress. The 5 time fields are the minute, the hour, the day of the month, the month and the day of the week. */2 in the minute field means every 2 minutes. The command below writes the crontab without the editor. Cron jobs have a short PATH (/usr/bin:/bin): for other commands, use the full path"
TASK_1_COMMAND_1="echo '*/2 * * * * logger EX200 in progress' | crontab -u hamid -"
TASK_1_COMMAND_2="crontab -l -u hamid"

# Task 2
TASK_2_QUESTION="As the user hamid, add a second cron job: at noon (12:00) on weekdays only (Monday to Friday), write the message Hello WeekDays to the system log"
TASK_2_ANSWER="Keep the first job: crontab -l writes the current jobs, and echo adds the new line. In the day of the week field, 1-5 is Monday to Friday, and 0 and 7 are Sunday. A dash gives a range, and a comma separates values (for example 1,3,5). For the weekend, use 6,0 or 6-7"
TASK_2_COMMAND_1="(crontab -l -u hamid; echo '0 12 * * 1-5 logger Hello WeekDays') | crontab -u hamid -"
TASK_2_COMMAND_2="crontab -l -u hamid"

# Task 3
TASK_3_QUESTION="Save the list of the cron jobs of hamid to /root/hamid_cron.txt"
TASK_3_ANSWER="crontab -l -u hamid shows the crontab of hamid. Only root can use -u for the crontab of another user. The crontab files are in /var/spool/cron"
TASK_3_COMMAND_1="crontab -l -u hamid > /root/hamid_cron.txt"

# Task 4
TASK_4_QUESTION="Verify that the first job ran: wait for its next run, then save the cron log lines of the job to /root/cron_runs.txt"
TASK_4_ANSWER="crond writes a CMD line for each job that it starts, in /var/log/cron and in the journal (identifier CROND). The first job runs at the next even minute. The message of logger is in the journal (journalctl -t hamid) and in /var/log/messages"
TASK_4_COMMAND_1="grep CMD /var/log/cron | grep hamid > /root/cron_runs.txt"
TASK_4_COMMAND_2="journalctl -t CROND | grep hamid"
TASK_4_COMMAND_3="journalctl -t hamid"

# Task 5
TASK_5_QUESTION="The user dave must not use cron. Deny dave in /etc/cron.deny, then verify that dave cannot list his crontab"
TASK_5_ANSWER="If /etc/cron.allow exists, only the users in it can use crontab. Else all users can use it, except the users in /etc/cron.deny. root can always use crontab. The change has an effect immediately"
TASK_5_COMMAND_1="echo dave >> /etc/cron.deny"
TASK_5_COMMAND_2="su - dave -c 'crontab -l'"

# Task 6
TASK_6_QUESTION="Remove all the cron jobs of hamid with one command"
TASK_6_ANSWER="crontab -r removes the full crontab of a user, and crontab -r -u hamid removes the crontab of hamid. After that, crontab -l -u hamid shows: no crontab for hamid"
TASK_6_COMMAND_1="crontab -r -u hamid"
TASK_6_COMMAND_2="crontab -l -u hamid"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# The state directory is safe to use: a real directory (not a link) that only root can write
_lab_state_ok() {
    [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" && "$(stat -c '%u %a' "$STATE_DIR" 2>/dev/null)" == "0 700" ]]
}

# The crontab text on stdin has an active job: $1 = regex for the 5 time fields, $2 = text in the logger command
_lab_cron_has() {
    awk -v T="$1" -v C="$2" '
        /^[[:space:]]*#/ || NF < 6 || $1 ~ /=/ { next }
        {
            t = $1 " " $2 " " $3 " " $4 " " $5
            cmd = $0; sub(/^[[:space:]]*([^[:space:]]+[[:space:]]+){5}/, "", cmd); gsub(/["\047]/, "", cmd)
        }
        t ~ T && cmd ~ /logger/ && index(cmd, C) { f = 1 }
        END { exit !f }'
}

JOB1_TIME='^([*]/2|0-59/2|0,2,4,6,8,10,12,14,16,18,20,22,24,26,28,30,32,34,36,38,40,42,44,46,48,50,52,54,56,58) [*] [*] [*] [*]$'
JOB2_TIME='^(0|00) 12 [*] [*] (1-5|[Mm][Oo][Nn]-[Ff][Rr][Ii]|1,2,3,4,5)$'

_lab_done() {
    _lab_state_ok && [[ -f "$STATE_DIR/done_$1" ]]
}

_lab_set_done() {
    _lab_state_ok && touch "$STATE_DIR/done_$1"
}

# Remove the lab users and their crontabs, and put back the cron files and crond (also after an unfinished run)
_lab_cleanup() {
    local u f
    if _lab_state_ok && [[ -f "$STATE_DIR/created" ]]; then
        for u in $LAB_USERS; do
            id "$u" &>/dev/null || continue
            crontab -r -u "$u" &>/dev/null
            pkill -KILL -u "$u" &>/dev/null
            userdel -f -r "$u" &>/dev/null
        done
        for f in cron.allow cron.deny; do
            if [[ -f "$STATE_DIR/$f" ]]; then
                cp -f "$STATE_DIR/$f" "/etc/$f"
            elif [[ "$f" == *.deny && -f "/etc/$f" ]]; then
                # The package installs an empty cron.deny
                : > "/etc/$f"
            else
                rm -f "/etc/$f"
            fi
        done
        if [[ "$(cat "$STATE_DIR/crond_active" 2>/dev/null)" != "active" ]]; then
            systemctl stop crond &>/dev/null
        fi
    fi
    rm -f $LAB_FILES
    rm -rf "$STATE_DIR"
}

# The lab needs cronie, and must not delete users that it did not make
check_prerequisites() {
    local found="" u
    PREREQ_OK=true
    if ! command -v crontab &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the cronie package (crontab and crond). Install it with dnf install -y cronie, then try again."
        return
    fi
    _lab_state_ok && [[ -f "$STATE_DIR/created" ]] && return
    for u in $LAB_USERS; do
        id "$u" &>/dev/null && found+=" $u,"
    done
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab creates and then deletes the users hamid and dave. These users are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    local f
    _lab_cleanup
    mkdir -m 700 "$STATE_DIR" || return

    echo -e "  ${DIM}• Backing up /etc/cron.allow and /etc/cron.deny...${RESET}"
    for f in cron.allow cron.deny; do
        [[ -f "/etc/$f" ]] && cp -a "/etc/$f" "$STATE_DIR/$f"
    done
    touch "$STATE_DIR/created"

    echo -e "  ${DIM}• Making sure that crond runs...${RESET}"
    systemctl is-active crond > "$STATE_DIR/crond_active" 2>/dev/null
    systemctl start crond &>/dev/null

    echo -e "  ${DIM}• Creating the users hamid and dave...${RESET}"
    useradd -m hamid &>/dev/null
    useradd -m dave &>/dev/null
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local jobs
    jobs=$(crontab -l -u hamid 2>/dev/null)

    # Task 0: hamid has a job every 2 minutes with logger (stays done when task 6 removes the crontab)
    if _lab_done 1 || _lab_cron_has "$JOB1_TIME" "EX200 in progress" <<< "$jobs"; then
        TASK_STATUS[0]="true"
        _lab_set_done 1
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: hamid has a job at 12:00 on Monday to Friday with logger (stays done when task 6 removes the crontab)
    if _lab_done 2 || _lab_cron_has "$JOB2_TIME" "Hello WeekDays" <<< "$jobs"; then
        TASK_STATUS[1]="true"
        _lab_set_done 2
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: the saved list has the two jobs
    if [[ -f /root/hamid_cron.txt ]] \
        && _lab_cron_has "$JOB1_TIME" "EX200 in progress" < /root/hamid_cron.txt \
        && _lab_cron_has "$JOB2_TIME" "Hello WeekDays" < /root/hamid_cron.txt; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the saved log has a CMD line of the first job of hamid, so the job ran
    if grep -q '(hamid) CMD (.*EX200 in progress' /root/cron_runs.txt 2>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: dave is in /etc/cron.deny, and crontab refuses dave
    if grep -qx '[[:space:]]*dave[[:space:]]*' /etc/cron.deny 2>/dev/null \
        && runuser -u dave -- crontab -l 2>&1 | grep -qi 'not allowed'; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi

    # Task 5: hamid has no crontab any more, after tasks 1 and 2 made it
    if _lab_done 1 && _lab_done 2 && ! crontab -l -u hamid &>/dev/null; then
        TASK_STATUS[5]="true"
    else
        TASK_STATUS[5]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Removing the crontabs and the users hamid and dave, and restoring the cron files...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
