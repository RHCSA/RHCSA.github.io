#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# LAB: Schedule system jobs with /etc/crontab, /etc/cron.d, /etc/cron.daily and anacron
# Host-machine terminal only.
# NOTE: prepare_lab backs up /etc/crontab and /etc/anacrontab, and creates the
# scripts /opt/scripts/backup.sh and /opt/scripts/cleanup.sh. cleanup_lab puts
# back the two files and removes the scripts, /etc/cron.d/cleanup,
# /etc/cron.daily/lab-report and the log files of the jobs.

IS_LAB=true
LAB_ID="cron_system_jobs"

QUESTION="Schedule system jobs with /etc/crontab, /etc/cron.d, /etc/cron.daily and anacron, then verify a job run"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=5

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_cron_system_jobs"
SCRIPT_DIR="/opt/scripts"
LAB_PATHS="/etc/cron.d/cleanup /etc/cron.daily/lab-report /opt/scripts/backup.sh /opt/scripts/cleanup.sh"
LAB_FILES="/root/anacron_runs.txt /var/tmp/lab_backup.log /var/tmp/lab_cleanup.log /var/log/lab-report.log /var/spool/anacron/lab-backup"

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Add a system job to /etc/crontab: run the script /opt/scripts/backup.sh as root at 03:00 every Sunday"
TASK_1_ANSWER="A job line in /etc/crontab and in /etc/cron.d has 6 fields before the command: the minute, the hour, the day of the month, the month, the day of the week, and the user that runs the command. In the day of the week field, 0 and 7 are Sunday. You can also edit /etc/crontab with vim. crond reads the changed file automatically"
TASK_1_COMMAND_1="echo '0 3 * * 0 root /opt/scripts/backup.sh' >> /etc/crontab"

# Task 2
TASK_2_QUESTION="Create the file /etc/cron.d/cleanup with a job that runs /opt/scripts/cleanup.sh as root every day at 23:30"
TASK_2_ANSWER="Put the system jobs of an application in their own file in /etc/cron.d, with the format of /etc/crontab. The file must belong to root, and other users must not write to it (mode 644)"
TASK_2_COMMAND_1="echo '30 23 * * * root /opt/scripts/cleanup.sh' > /etc/cron.d/cleanup"
TASK_2_COMMAND_2="ls -l /etc/cron.d/cleanup"

# Task 3
TASK_3_QUESTION="Create the script /etc/cron.daily/lab-report. It must add the text Daily report and the date to /var/log/lab-report.log one time each day"
TASK_3_ANSWER="run-parts runs each executable file in /etc/cron.daily one time each day (anacron starts it). Give the script a name without an extension such as .sh, and make it executable. The scripts in /etc/cron.hourly, /etc/cron.weekly and /etc/cron.monthly run in the same way"
TASK_3_COMMAND_1="printf '#!/bin/bash\necho Daily report \$(date) >> /var/log/lab-report.log\n' > /etc/cron.daily/lab-report"
TASK_3_COMMAND_2="chmod 755 /etc/cron.daily/lab-report"
TASK_3_COMMAND_3="ls -l /etc/cron.daily"

# Task 4
TASK_4_QUESTION="Add an anacron job to /etc/anacrontab: every 3 days, 10 minutes after anacron starts, with the job identifier lab-backup, run /opt/scripts/backup.sh. Then test the syntax of /etc/anacrontab"
TASK_4_ANSWER="An anacrontab line has 4 fields: the period in days (or @daily, @weekly, @monthly), the delay in minutes, the job identifier, and the command. anacron runs a job that did not run in its period, also when the system was off at the planned time. anacron -T tests the file: no output and the exit status 0 mean that the file is correct"
TASK_4_COMMAND_1="echo '3 10 lab-backup /opt/scripts/backup.sh' >> /etc/anacrontab"
TASK_4_COMMAND_2="anacron -T && echo The anacrontab is correct"

# Task 5
TASK_5_QUESTION="Verify the anacron job: run the job lab-backup now, without its delay, then save the anacron log lines of the job to /root/anacron_runs.txt"
TASK_5_ANSWER="anacron -f runs a job also when its period is not over, and -n runs it without the delay. The job identifier selects one job. anacron writes the start and the end of each job in /var/log/cron and in the journal (identifier anacron). /var/spool/anacron/lab-backup has the date of the last run"
TASK_5_COMMAND_1="anacron -f -n lab-backup"
TASK_5_COMMAND_2="grep lab-backup /var/log/cron > /root/anacron_runs.txt"
TASK_5_COMMAND_3="journalctl -t anacron | grep lab-backup"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# The state directory is safe to use: a real directory (not a link) that only root can write
_lab_state_ok() {
    [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" && "$(stat -c '%u %a' "$STATE_DIR" 2>/dev/null)" == "0 700" ]]
}

# The cron file $1 has an active job: $2 = regex for the 5 time fields, $3 = user, $4 = command
_lab_sys_cron_has() {
    awk -v T="$2" -v U="$3" -v C="$4" '
        /^[[:space:]]*#/ || NF < 7 || $1 ~ /=/ { next }
        {
            t = $1 " " $2 " " $3 " " $4 " " $5
            cmd = $0; sub(/^[[:space:]]*([^[:space:]]+[[:space:]]+){6}/, "", cmd); sub(/[[:space:]]+$/, "", cmd)
        }
        t ~ T && $6 == U && cmd == C { f = 1 }
        END { exit !f }' "$1" 2>/dev/null
}

# Put back the system files and remove what the lab made (also after an unfinished run)
_lab_cleanup() {
    local f
    if _lab_state_ok && [[ -f "$STATE_DIR/created" ]]; then
        for f in crontab anacrontab; do
            [[ -f "$STATE_DIR/$f" ]] && cp -f "$STATE_DIR/$f" "/etc/$f"
        done
        rm -f $LAB_PATHS
        [[ -f "$STATE_DIR/made_script_dir" ]] && rmdir "$SCRIPT_DIR" &>/dev/null
        rm -f $LAB_FILES
    fi
    rm -rf "$STATE_DIR"
}

# The lab needs cronie and anacron, and must not delete files that it did not make
check_prerequisites() {
    local found="" p
    PREREQ_OK=true
    if ! command -v crontab &>/dev/null || ! command -v anacron &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the packages cronie and cronie-anacron. Install them with dnf install -y cronie cronie-anacron, then try again."
        return
    fi
    _lab_state_ok && [[ -f "$STATE_DIR/created" ]] && return
    for p in $LAB_PATHS; do
        [[ -e "$p" ]] && found+=" $p,"
    done
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab creates and then deletes ${LAB_PATHS// /, }. These files are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    local f
    _lab_cleanup
    mkdir -m 700 "$STATE_DIR" || return

    echo -e "  ${DIM}• Backing up /etc/crontab and /etc/anacrontab...${RESET}"
    for f in crontab anacrontab; do
        [[ -f "/etc/$f" ]] && cp -a "/etc/$f" "$STATE_DIR/$f"
    done
    touch "$STATE_DIR/created"

    echo -e "  ${DIM}• Creating the scripts in ${SCRIPT_DIR}...${RESET}"
    if [[ ! -d "$SCRIPT_DIR" ]]; then
        mkdir -p "$SCRIPT_DIR"
        touch "$STATE_DIR/made_script_dir"
    fi
    printf '#!/bin/bash\necho "backup done: $(date)" >> /var/tmp/lab_backup.log\n' > "$SCRIPT_DIR/backup.sh"
    printf '#!/bin/bash\necho "cleanup done: $(date)" >> /var/tmp/lab_cleanup.log\n' > "$SCRIPT_DIR/cleanup.sh"
    chmod 755 "$SCRIPT_DIR/backup.sh" "$SCRIPT_DIR/cleanup.sh"
    rm -f $LAB_FILES
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local mode

    # Task 0: /etc/crontab runs backup.sh as root at 03:00 on Sunday
    if _lab_sys_cron_has /etc/crontab '^(0|00) (3|03) [*] [*] (0|7|[Ss][Uu][Nn])$' root /opt/scripts/backup.sh; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: /etc/cron.d/cleanup runs cleanup.sh as root at 23:30 each day, and only root can write the file
    mode=$(stat -c '%u %a' /etc/cron.d/cleanup 2>/dev/null)
    if [[ "${mode% *}" == "0" ]] && (( (8#${mode#* } & 8#022) == 0 )) \
        && _lab_sys_cron_has /etc/cron.d/cleanup '^30 23 [*] [*] [*]$' root /opt/scripts/cleanup.sh; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: an executable script in /etc/cron.daily that writes to /var/log/lab-report.log
    mode=$(stat -c '%a' /etc/cron.daily/lab-report 2>/dev/null)
    if [[ -f /etc/cron.daily/lab-report && -n "$mode" ]] && (( (8#$mode & 8#100) != 0 )) \
        && head -n 1 /etc/cron.daily/lab-report | grep -q '^#!' \
        && grep -q '/var/log/lab-report.log' /etc/cron.daily/lab-report; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the anacron job line is in /etc/anacrontab, and the file has no errors
    if awk '!/^[[:space:]]*#/ && $1 == "3" && $2 == "10" && $3 == "lab-backup" {
                c = $0; sub(/^[[:space:]]*([^[:space:]]+[[:space:]]+){3}/, "", c); sub(/[[:space:]]+$/, "", c)
                if (c == "/opt/scripts/backup.sh") f = 1
            }
            END { exit !f }' /etc/anacrontab 2>/dev/null && anacron -T &>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: the job ran (timestamp file and backup log), and the saved log has the anacron lines of the job
    if [[ -s /var/spool/anacron/lab-backup && -s /var/tmp/lab_backup.log ]] \
        && grep -q "Job .lab-backup. started" /root/anacron_runs.txt 2>/dev/null; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Restoring /etc/crontab and /etc/anacrontab, and removing the lab jobs and scripts...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
